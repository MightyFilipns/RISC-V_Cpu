parameter DM_BITS          =       2; // Set this parameter to control how many Data Mask bits are used
parameter ADDR_BITS        =      13; // MAX Address Bits
parameter ROW_BITS         =      13; // Set this parameter to control how many Address bits are used
parameter COL_BITS         =      10; // Set this parameter to control how many Column bits are used
parameter DQ_BITS          =      16; // Set this parameter to control how many Data bits are used       **Same as part bit width**
parameter DQS_BITS         =       2; // Set this parameter to control how many Dqs bits are used
parameter BA_BITS          =       3;

module CPU_top(
    input wire clock,

    output wire  ck,
    output wire  ck_n,
    output wire  cke,
    output wire  rst_n,

    output wire  cs_n,
    output wire  ras_n,
    output wire  cas_n,
    output wire  we_n,

    inout   [DM_BITS-1:0]   dm_tdqs,
    output wire  [BA_BITS-1:0]   ba,
    output wire  [ADDR_BITS-1:0] addr,
    inout   [DQ_BITS-1:0]   dq,

    inout   [DQS_BITS-1:0]  dqs,
    inout   [DQS_BITS-1:0]  dqs_n,
    output wire  odt,
    input wire RX,
    output wire TX,

    output wire ledout,
    output reg ledout2,
    input wire cpu_enable,
    input wire uart_enable,

    input wire debug_btn,
    input wire debug_btn2,
    input wire do_break,

    output wire tx_out,
    output wire recv_dbg,
    output wire recv_dbg2
);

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
assign recv_dbg = TX;
assign recv_dbg2 = 0;

reg interrupts_enabled = 0;
reg do_break_deb = 0;

wire [7:0] recv_data;
reg cpu_enable_deb = 0;
reg cntrl_reset = 0;

reg [4:0] flush_cntr = 0;

wire ddr_rst;
wire init_calib_complete;

reg [26:0] cmd_addr = 0;

reg [127:0] data_temp = 0;
reg [15:0] wr_data_mask = 0;
wire [127:0] wr_data = data_temp; //(ram_data == DataTrans ? data_temp : (128'(write_value) << (8'(eff_addr[3:0]) << 3)));
reg wr_data_en = 0;
reg wr_data_end = 0;
wire wr_data_rdy;

wire rd_data_valid;
wire [127:0] rd_data;
wire rd_data_end;

wire sr_ack;
wire ref_ack;

wire pll_lock;

reg [22:0] bounce_cntr = 5000000;

reg dbg_btn_val = 0;
reg interrupt_enable_btn = 1;

reg [23:0] cntr2 = 10000000;

wire cmd_ready;
`define READ 1
`define WRITE 0
reg [2:0] cmd;
reg cmd_en = 0;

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

ram_data_state_e ram_data = Waiting;

assign ledout = ~(ram_data == Waiting);
assign ledout2 = ~0;

logic [15:0] temp_data_mask; 

reg [2:0] cool_down = 0;

wire is_single_row;

reg can_set_btn = 1;
 
wire cache_hit;
reg update_cache = 0;

wire cache_data;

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

UART_read uart_data(
    .clock(controller_clock),
    .rx(RX),
    .reset(cntrl_reset),
    .recieve(recv_data),
    .recv_data_ready(recv_data_ready)
);

Gowin_rPLL main_pll(
    .clkout(chip_clock), //output clkout
    .lock(pll_lock), //output lock
    .clkoutd(main_clock), //output clkoutd
    .clkin(clock) //input clkin
);

always_ff @(posedge main_clock) begin
    if(bounce_cntr == 0) begin
        bounce_cntr <= 5000000;
        cntrl_reset <= uart_enable;
        dbg_btn_val <= debug_btn;
        interrupt_enable_btn <= debug_btn2;
        cpu_enable_deb <= cpu_enable;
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


/*
DataCache data_cache(
    .clock(controller_clock),
    .reset(cntrl_reset),
    .phy_addr(eff_addr),
    .data_in(write_value),
    .update(update_cache),
    .hit(cache_hit),
    .out_data(cache_data)
);
*/
task automatic HandleRead();
    if(!load_waiting) begin
        cmd <= `READ;
        cmd_en <= 1;
        cmd_addr <= 27'(eff_addr >> 1);
        load_waiting <= 1;
    end else if(rd_data_end) begin
        load_waiting <= 0;
        cmd_en <= 0;
        read_value <= eff_addr[0] ? (rd_data[63:0] >> 8) : rd_data[63:0];
        load_done <= 1;
        cool_down <= 4;
    end else begin
        cmd_en <= 0;
    end
endtask

always_ff @(posedge controller_clock) begin

    if(cmd_ready & init_calib_complete) begin
        if(do_store & wr_data_rdy & cool_down == 0) begin
            cmd <= `WRITE;
            cmd_addr <= 27'(eff_addr >> 1);
            cmd_en <= 1;
            wr_data_en <= 1;
            wr_data_end <= 1;
            store_done <= 1;
            wr_data_mask <= ~temp_data_mask;
            cool_down <= 4;
            data_temp <= (128'(write_value) << (8'(eff_addr[3:0]) << 3));
        end else
        if(do_load & cool_down == 0) begin
            HandleRead();
        end else begin
            if(ram_data == Waiting) begin
                cmd_en <= 0;
                wr_data_en <= 0;
                wr_data_end <= 0;
                load_done <= 0;
                store_done <= 0;
            end
        end

        if (cool_down != 0) begin
            cool_down <= cool_down - 3'b1;
        end

        if ((!data_transfered) & recv_data_ready) begin
            if (recv_data == 8'hFE) begin
                ram_data <= Len1;
                data_transfered <= 1;
            end
        end
        unique case (ram_data)
            Waiting: begin
            end
            Len1: if (recv_data_ready) begin
                data_cntr_reg[7:0] <= recv_data;
                ram_data <= Len2;
            end
            Len2: if (recv_data_ready) begin
                data_cntr_reg[15:8] <= recv_data;
                ram_data <= Len3;
            end
            Len3: if (recv_data_ready) begin
                data_cntr_reg[23:16] <= recv_data;
                ram_data <= Len4;
            end
            Len4: if (recv_data_ready) begin
                data_cntr_reg[31:24] <= recv_data;
                ram_data <= DataTrans;
                flush_cntr <= 16;
                cmd <= `WRITE;
                cmd_addr <= 26'hFF7F8;
            end
            DataTrans: begin
                if (data_cntr_reg == 0) begin
                    ram_data <= Waiting;
                end else begin
                    if (recv_data_ready) begin
                        data_cntr_reg <= data_cntr_reg - 1;
                        data_temp <= (data_temp >> 8) | (recv_data << 120);
                        flush_cntr <= flush_cntr - 5'b1;
                    end
                end
                if (flush_cntr == 0) begin
                    flush_cntr <= 16;
                    cmd_addr <= cmd_addr + 8;
                    cmd_en <= 1;
                    wr_data_en <= 1;
                    wr_data_end <= 1;
                    //xor_bfr <= xor_bfr ^ data_temp;
                end else begin
                    cmd_en <= 0;
                    wr_data_en <= 0;
                    wr_data_end <= 0;
                end
            end
            default: begin $display("UNREACHABLE"); /*$finish();*/ end
        endcase
    end else
        cmd_en <= 0;
end

DDR3_Memory_Interface_Top mem(
		.clk(main_clock), //input clk
		.memory_clk(chip_clock), //input memory_clk
		.pll_lock(pll_lock), //input pll_lock
		.rst_n(cntrl_reset), //input rst_n
		.clk_out(controller_clock), //output clk_out
		.ddr_rst(ddr_rst), //output ddr_rst
		.init_calib_complete(init_calib_complete), //output init_calib_complete

		.cmd_ready(cmd_ready), //output cmd_ready
		.cmd(cmd), //input [2:0] cmd
		.cmd_en(cmd_en), //input cmd_en
		.addr(cmd_addr), //input [26:0] addr

		.wr_data_rdy(wr_data_rdy), //output wr_data_rdy
		.wr_data(wr_data), //input [127:0] wr_data
		.wr_data_en(wr_data_en), //input wr_data_en
		.wr_data_end(wr_data_end), //input wr_data_end
		.wr_data_mask(wr_data_mask), //input [15:0] wr_data_mask

		.rd_data(rd_data), //output [127:0] rd_data
		.rd_data_valid(rd_data_valid), //output rd_data_valid
		.rd_data_end(rd_data_end), //output rd_data_end

		.sr_req(1'b0), //input sr_req
		.ref_req(1'b0), //input ref_req
		.sr_ack(sr_ack), //output sr_ack
		.ref_ack(ref_ack), //output ref_ack

		.burst(1'b0), //input burst


		.O_ddr_addr(addr), //output [13:0] O_ddr_addr
		.O_ddr_ba(ba), //output [2:0] O_ddr_ba
		.O_ddr_cs_n(cs_n), //output O_ddr_cs_n
		.O_ddr_ras_n(ras_n), //output O_ddr_ras_n
		.O_ddr_cas_n(cas_n), //output O_ddr_cas_n
		.O_ddr_we_n(we_n), //output O_ddr_we_n
		.O_ddr_clk(ck), //output O_ddr_clk
		.O_ddr_clk_n(ck_n), //output O_ddr_clk_n
		.O_ddr_cke(cke), //output O_ddr_cke
		.O_ddr_odt(odt), //output O_ddr_odt
		.O_ddr_reset_n(rst_n), //output O_ddr_reset_n
		.O_ddr_dqm(dm_tdqs), //output [1:0] O_ddr_dqm
		.IO_ddr_dq(dq), //inout [15:0] IO_ddr_dq
		.IO_ddr_dqs(dqs), //inout [1:0] IO_ddr_dqs
		.IO_ddr_dqs_n(dqs_n) //inout [1:0] IO_ddr_dqs_n
);


endmodule
