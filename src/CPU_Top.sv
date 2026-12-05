parameter DM_BITS          =       2; // Set this parameter to control how many Data Mask bits are used
parameter ADDR_BITS        =      14; // MAX Address Bits
//parameter ROW_BITS         =      14; // Set this parameter to control how many Address bits are used
//parameter COL_BITS         =      10; // Set this parameter to control how many Column bits are used
parameter DQ_BITS          =      16; // Set this parameter to control how many Data bits are used       **Same as part bit width**
parameter DQS_BITS         =       2; // Set this parameter to control how many Dqs bits are used
parameter BA_BITS          =       3;

module CPU_top(
    input wire board_clock,

    output wire  ddr3_ck_n,
    output wire  ddr3_ck_p,
    output wire  ddr3_cke,
    output wire  ddr3_reset_n,

    output wire  ddr3_cs_n,
    output wire  ddr3_ras_n,
    output wire  ddr3_cas_n,
    output wire  ddr3_we_n,

    output   [DM_BITS-1:0]   ddr3_dm,
    output wire  [BA_BITS-1:0]   ddr3_ba,
    output wire  [ADDR_BITS-1:0] ddr3_addr,
    inout   [DQ_BITS-1:0]   ddr3_dq,

    inout   [DQS_BITS-1:0]  ddr3_dqs_p,
    inout   [DQS_BITS-1:0]  ddr3_dqs_n,
    output wire  ddr3_odt,
    
    input wire RX,
    output wire TX,

    output wire ledout,
    output reg ledout2,
    input wire cpu_enable,
    input wire uart_enable,

    input wire debug_btn,
    //input wire debug_btn2,

    output wire tx_out,
    //output wire recv_dbg,
    //output wire recv_dbg2
    
    inout [7:0] ft_usb,
    input wire ft_rxf,
    input wire ft_txe,
    output wire ft_rd,
    output wire ft_wr,
    output wire ft_siwu,
    input wire ft_clk,
    output wire ft_oe
);

assign ft_siwu = 1;
assign ft_wr = 0;
assign ft_usb = !ft_oe ? 8'bz : 8'b0;
wire [7:0] ft_data = ft_usb;

// 320 MHz
wire chip_clock;
// 50 MHZ
wire main_clock;
// 80 MHz
wire controller_clock;

wire do_store;
wire [63 : 0] write_value;
reg load_done = 0;
reg store_done = 0;
reg [63 : 0] read_value = 0;
wire [63 : 0] eff_addr;
wire do_load;
wire [7:0] DataSize;

assign tx_out = RX;
//assign recv_dbg = TX;
//assign recv_dbg2 = 0;

reg interrupts_enabled = 0;
reg do_break_deb = 0;

wire [7:0] recv_data;
reg cpu_enable_deb = 0;
reg cntrl_reset = 0;

reg [4:0] flush_cntr = 0;

wire init_calib_complete;

reg [27:0] app_addr = 0;

reg [127:0] data_temp = 0;
reg [15:0] app_wdf_mask = 0;
wire [127:0] app_wdf_data = data_temp; //(ram_data == DataTrans ? data_temp : (128'(write_value) << (8'(eff_addr[3:0]) << 3)));
reg app_wdf_wren = 0;
reg app_wdf_end = 0;
wire app_wdf_rdy;

wire app_rd_data_valid;
wire [127:0] app_rd_data;
wire app_rd_data_end;

wire sr_ack;
wire ref_ack;
wire app_zq_ack;
wire [11:0] dev_temp;
wire mem_ui_rst;

wire pll_lock;

reg [22:0] bounce_cntr = 5000000;

reg dbg_btn_val = 0;

reg [23:0] cntr2 = 10000000;

wire app_rdy;
`define READ 1
`define WRITE 0
reg [2:0] app_cmd;
reg app_en = 0;

reg load_waiting = 0;

reg data_transfered = 0;
reg [31:0] data_cntr_reg = 0;

typedef enum bit[3:0]
{
    Waiting,
    Len1,
    Len2,
    Len3,
    Len4,
    DataTrans,
    Done
} ram_data_state_e;

ram_data_state_e ram_data = Len1;

assign ledout = ~(ram_data == Waiting);
assign ledout2 = cpu_enable_deb;

logic [15:0] temp_data_mask; 

reg [2:0] cool_down = 0;

wire is_single_row;

reg can_set_btn = 1;
 
wire cache_hit;
reg update_cache = 0;

wire [127:0] cache_data;

reg do_cache_fill = 0;
// MIG does not hold app_rd_data after app_rd_data_valid, so latch it for the fill
reg [127:0] fill_buf = 0;
(* ASYNC_REG = "true" *)
reg cr1 = 1;
(* ASYNC_REG = "true" *)
reg cr2 = 1;

wire ft_rxf_int = ft_rxf;

RISC_V_Cpu cpu(
    .clock(controller_clock),
    .do_store_o(do_store),
    .write_value(write_value),
    .load_done_in(load_done),
    .read_value_o(read_value),
    .eff_addr(eff_addr),
    .do_load_o(do_load),
    .DataSize(DataSize),
    .store_done_in(store_done),
    .RX(RX),
    .TX(TX),
    .enable(cpu_enable_deb)
);

clk_wiz_0 plls
 (

   .mig_ref(main_clock),
   .resetn(uart_enable),
   .clk_in1(board_clock)
 );

reg terminal = 0;

(* ASYNC_REG = "true" *)
reg ue1 = 1;
(* ASYNC_REG = "true" *)
reg ue2 = 1;

wire almost_full;
wire fi_full;
wire fi_empty;
assign ft_oe = 0;
assign ft_rd = almost_full;

reg rd_en = 1;
wire[7:0] fi_dout;

fifo_generator_0 inst (
    .rst(!cntrl_reset),
    .wr_clk(ft_clk),
    .rd_clk(controller_clock),
    .din(ft_data),
    .wr_en(!ft_rxf_int & !ft_rd),
    .rd_en(rd_en),
    .dout(fi_dout),
    .full(fi_full),
    .almost_full(almost_full),
    .empty(fi_empty)
);



reg read_fifo_cycle = 0;

always_ff @(posedge board_clock) begin
    terminal <= (bounce_cntr == 23'd1);
    
    ue1 <= uart_enable;
    ue2 <= ue1;
    
    if(terminal) begin
        bounce_cntr <= 5000000;
        cntrl_reset <= ue2;
        dbg_btn_val <= debug_btn;
    end else begin
        bounce_cntr <= bounce_cntr - 23'b1;
    end
end

always_comb begin
    unique case(DataSize)
        8:  temp_data_mask = 16'b1 << eff_addr[3:0];
        16: temp_data_mask = 16'b11 << eff_addr[3:0];
        32: temp_data_mask = 16'b1111 << eff_addr[3:0];
        64: temp_data_mask = 16'b11111111 << eff_addr[3:0];
        default: temp_data_mask = '0;
    endcase
/*
    unique case(DataSize)
        8:  is_single_row = 0; // Always in a single block
        16: is_single_row = eff_addr[3:0] == 4'b1111;
        32: is_single_row = eff_addr[3:0] == 4'b1101 || eff_addr[3:1] == 3'b111;
        64: is_single_row = eff_addr[3] == 1 && |eff_addr[2:0];
        default: is_single_row = 1;
    endcase*/
end


DataCache data_cache(
    .clock(controller_clock),
    .reset(cntrl_reset),
    .phy_addr(eff_addr),
    .data_in(write_value),
    .update(update_cache),
    .hit(cache_hit),
    .out_data(cache_data),
    .DataSize(DataSize),
    .fill(do_cache_fill),
    .fill_data(fill_buf)
);

task automatic HandleRead();
    if(cache_hit) begin
        read_value <= cache_data[63:0];
        load_done <= 1;
        cool_down <= 5;
        load_waiting <= 0;
    end else begin
        if(!load_waiting && app_rdy) begin
            app_cmd <= `READ;
            app_en <= 1;
            app_addr <= {eff_addr[27:4], 3'b000};
            load_waiting <= 1;
        end
        if(app_en && app_rdy) begin
            app_en <= 0;
        end
        if(app_rd_data_valid) begin
            load_waiting <= 0;
            read_value <= (app_rd_data >> {eff_addr[3:0], 3'b000});
            load_done <= 1;
            cool_down <= 5;
            fill_buf <= app_rd_data;
            update_cache <= 1;
            do_cache_fill <= 1;

        end
    end
endtask

(* ASYNC_REG = "true" *)
reg ce1 = 1;
(* ASYNC_REG = "true" *)
reg ce2 = 1;

reg schd_write = 0;

reg write_done = 0;

always_ff @(posedge controller_clock) begin
    read_fifo_cycle <= rd_en && !fi_empty;

    ce1 <= cpu_enable;
    ce2 <= ce1;

    cr1 <= cntrl_reset;
    cr2 <= cr1;

    if(~ce2) begin
       cpu_enable_deb <= 1;
    end

    update_cache <= 0;
    do_cache_fill <= 0;

    
    if (read_fifo_cycle && (ram_data == DataTrans)) begin
        data_cntr_reg <= data_cntr_reg - 1;
        data_temp <= (data_temp >> 8) | (fi_dout << 120);
        flush_cntr <= flush_cntr - 5'b1;
        if(flush_cntr == 1) begin
            rd_en <= 0;
            schd_write <= 1;
            // We assume that the FIFO can accept data at anytime
            app_wdf_wren <= 1;
            app_wdf_end <= 1;
        end
        // now data is written evey cycle so when the datais commited to ram it lags one behind fix
    end

    if(init_calib_complete) begin
        if(do_store) begin
            if(!schd_write && (cool_down == 0)) begin
                app_wdf_wren <= 1;
                app_wdf_end <= 1;
                app_wdf_mask <= ~temp_data_mask;
                data_temp <= (128'(write_value) << (8'(eff_addr[3:0]) << 3));
                schd_write <= 1;
                if (cache_hit)
                    update_cache <= 1;
            end else begin
                app_wdf_wren <= 0;
                app_wdf_end <= 0;
            end
        
            if(app_rdy && app_en) begin
                store_done <= 1;
                app_en <= 0;
                schd_write <= 0;
                cool_down <= 7;
                write_done <= 0;
            end
            else if(app_rdy && (cool_down == 0) && !write_done) begin
                app_cmd <= `WRITE;
                app_addr <= 28'(eff_addr >> 1);
                app_en <= 1;
                write_done <= 1;
            end
        end
        else if(do_load & cool_down == 0) begin
            HandleRead();
        end
        else if(ram_data == Waiting) begin
            app_en <= 0;
            app_wdf_wren <= 0;
            app_wdf_end <= 0;
            load_done <= 0;
            store_done <= 0;
        end

        if (cool_down != 0) begin
            cool_down <= cool_down - 3'b1;
        end

        unique case (ram_data)
            Waiting: begin
            end
            Len1: if (read_fifo_cycle) begin
                data_cntr_reg[7:0] <= fi_dout;
                ram_data <= Len2;
            end
            Len2: if (read_fifo_cycle) begin
                data_cntr_reg[15:8] <= fi_dout;
                ram_data <= Len3;
            end
            Len3: if (read_fifo_cycle) begin
                data_cntr_reg[23:16] <= fi_dout;
                ram_data <= Len4;
            end
            Len4: if (read_fifo_cycle) begin
                data_cntr_reg[31:24] <= fi_dout;
                ram_data <= DataTrans;
                flush_cntr <= 16;
                app_cmd <= `WRITE;
                app_addr <= 28'hFF800;
            end
            DataTrans: begin
                if(schd_write) begin
                    if(flush_cntr == 0)
                        flush_cntr <=  read_fifo_cycle ? 15 : 16;
                    app_wdf_wren <= 0;
                    app_wdf_end <= 0;
                    if(app_rdy) begin
                        app_en <= 1;
                        schd_write <= 0;
                    end
                end
                if(app_en && app_rdy) begin
                    rd_en <= 1;
                    app_en <= 0;
                    app_addr <= app_addr + 8;
                    if (data_cntr_reg == 0) begin
                        ram_data <= Waiting;
                    end
                end
            end
            default: begin $display("UNREACHABLE"); /*$finish();*/ end
        endcase
    end else
        app_en <= 0;
end


ddr3_mem_controller u_ddr3_mem_controller
      (
       
       
// Memory interface ports
       .ddr3_addr                      (ddr3_addr),
       .ddr3_ba                        (ddr3_ba),
       .ddr3_cas_n                     (ddr3_cas_n),
       .ddr3_ck_n                      (ddr3_ck_n),
       .ddr3_ck_p                      (ddr3_ck_p),
       .ddr3_cke                       (ddr3_cke),
       .ddr3_ras_n                     (ddr3_ras_n),
       .ddr3_we_n                      (ddr3_we_n),
       .ddr3_dq                        (ddr3_dq),
       .ddr3_dqs_n                     (ddr3_dqs_n),
       .ddr3_dqs_p                     (ddr3_dqs_p),
       .ddr3_reset_n                   (ddr3_reset_n),
       .init_calib_complete            (init_calib_complete),
      
       .ddr3_cs_n                      (ddr3_cs_n),
       .ddr3_dm                        (ddr3_dm),
       .ddr3_odt                       (ddr3_odt),
// Application interface ports
       .app_addr                       (app_addr),
       .app_cmd                        (app_cmd),
       .app_en                         (app_en),
       
       .app_wdf_data                   (app_wdf_data),
       .app_wdf_end                    (app_wdf_end),
       .app_wdf_wren                   (app_wdf_wren),
       
       .app_rd_data                    (app_rd_data),
       .app_rd_data_end                (app_rd_data_end),
       .app_rd_data_valid              (app_rd_data_valid),
       
       .app_rdy                        (app_rdy),
       .app_wdf_rdy                    (app_wdf_rdy),
       
       .app_sr_req                     (1'b0),
       .app_ref_req                    (1'b0),
       .app_zq_req                     (1'b0),
       
       .app_sr_active                  (sr_ack),
       .app_ref_ack                    (ref_ack),
       .app_zq_ack                     (app_zq_ack),
       
       .ui_clk                         (controller_clock),
       .ui_clk_sync_rst                (mem_ui_rst),
      
       .app_wdf_mask                   (app_wdf_mask),
      
       
// System Clock Ports
       .sys_clk_i                       (main_clock),
// Reference Clock Ports
       //.clk_ref_i                      (main_clock),
       .device_temp                    (dev_temp),
       
       .sys_rst                        (cntrl_reset)
       );

endmodule
