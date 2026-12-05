module IOMMU(
input wire clock,
input wire do_load_in,
input wire do_store_in,

input wire[63:0] phy_addr_in,
input wire [63:0] write_value_in,

input wire [63:0] read_value_mem,

output reg[63:0] out_val,

output reg do_load_out,
output reg do_store_out,

input wire load_done,
output reg load_done_out,

input wire store_done,
output reg store_done_out,

input wire [63:0] MTIME,
input wire [63:0] MTIMECMP,
output reg [63:0] mtimecmp_new_val,
output reg write_mtimecmp,

input wire RX,
output wire TX,

input wire reset,
output wire s_interrupt
);

reg [7:0] UART_regs [8];

reg [7:0] RBR = 0;
reg [7:0] THR = 0;

reg [3:0] IER = 0;

reg [7:0] DLL = 0;
reg [7:0] DLM = 0;

`define LCR 3
`define MCR 4
`define LSR 5
`define MSR 6
`define SCR 7

wire DLAB = UART_regs[`LCR][7];

reg do_send = 0;
wire recv_data_ready;
wire can_send;

UART uart
(
    .clock(clock),
    .rx(RX),
    .tx(TX),
    .reset(reset),
    .to_send(THR),
    .input_valid(do_send),
    .recieve(RBR),
    .recv_data_ready(recv_data_ready),
    .can_send(can_send)
);

reg old_can_send = 0;
reg old_recv = 0;


reg trans_empty = 1;
reg data_aval = 0;
//reg lsr_changed = 0;

// PLIC
`define UART_ID 1
reg[2:0] uart_priority;
reg uart_pending;
// PLIC gateway: set on claim, cleared on complete; the source can't re-pend while in service
reg uart_in_service = 0;
reg m_uart_enable;
reg s_uart_enable;

reg[2:0] m_priority_thrs;
reg[2:0] s_priority_thrs;

// OpenSBI disables all M-mode interrupts
//wire m_interrupt = m_uart_enable && uart_pending && (uart_priority > m_priority_thrs);
assign s_interrupt = s_uart_enable && uart_pending && (uart_priority > s_priority_thrs);

wire is_io = (phy_addr_in[63:32] == 32'h0) &&
             ( (phy_addr_in[31:24] == 8'h10) ||   // UART
               (phy_addr_in[31:24] == 8'h30) ||   // PLIC
               (phy_addr_in[31:24] == 8'h40) );   // CLINT

always_ff @(posedge clock) begin

    if (do_send) begin
        do_send <= 0;
    end

    if (old_can_send != can_send && can_send) begin
        if (IER[1]) begin
            trans_empty <= 1;
            // do interrupt
        end
        UART_regs[`LSR][5] <= 1;
        UART_regs[`LSR][6] <= 1;
    end

    old_can_send <= can_send;

    if (old_recv != recv_data_ready && recv_data_ready) begin
        if (IER[0]) begin
            data_aval <= 1;
            // do interrupt
        end
        UART_regs[`LSR][0] <= 1;
    end

    old_recv <= recv_data_ready;

    if (!reset) begin
        UART_regs[`LCR] <= 8'b00000011;
        UART_regs[`MCR] <= 0;
        UART_regs[`LSR] <= 0;
        // UART_regs[`MSR] <= 0;
        UART_regs[`SCR] <= 0;
    end

    if((trans_empty | data_aval) && !uart_in_service)
        uart_pending <= 1;

    do_load_out     <= 0;
    do_store_out    <= 0;
    write_mtimecmp  <= 0;
    load_done_out <= load_done;
    store_done_out <= store_done;

    if (load_done) begin
        do_load_out <= 0;
        out_val <= read_value_mem;
    end else if (store_done) begin
        do_store_out <= 0;
    end else if (do_load_in || do_store_in) begin
        if(is_io) begin
        unique casez (phy_addr_in[31:24])

            // ---------------- CLINT (0x40xxxxxx) ----------------
            8'h40: begin
                unique casez (phy_addr_in[23:0])
                    24'h00BFF8: begin /*MTIME*/
                        if (do_load_in) begin
                            out_val <= MTIME;
                            load_done_out <= 1;
                        end
                    end
                    24'h004000: begin /*MTIMECMP*/
                        if (do_load_in) begin
                            out_val <= MTIMECMP;
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            write_mtimecmp <= 1;
                            mtimecmp_new_val <= write_value_in;
                            store_done_out <= 1;
                        end
                    end
                    24'h000000: begin /*MSIP*/
                        if (do_load_in) begin
                            out_val <= 0;
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            store_done_out <= 1;
                        end
                    end
                    default: begin
                        do_load_out <= do_load_in;
                        do_store_out <= do_store_in;
                    end
                endcase
            end

            // ---------------- PLIC (0x30xxxxxx) ----------------
            8'h30: begin
                unique casez (phy_addr_in[23:0])
                    24'h000004: begin
                        if (do_load_in) begin
                            out_val <= {61'd0, uart_priority};
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            uart_priority <= write_value_in[2:0];
                            store_done_out <= 1;
                        end
                    end
                    24'h001000: begin
                        if (do_load_in) begin
                            out_val <= {62'd0, uart_pending, 1'b0};
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            uart_pending <= write_value_in[1];
                            store_done_out <= 1;
                        end
                    end
                    24'h002000: begin
                        if (do_load_in) begin
                            out_val <= {62'd0, m_uart_enable, 1'b0};
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            m_uart_enable <= write_value_in[1];
                            store_done_out <= 1;
                        end
                    end
                    24'h002080: begin
                        if (do_load_in) begin
                            out_val <= {62'd0, s_uart_enable, 1'b0};
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            s_uart_enable <= write_value_in[1];
                            store_done_out <= 1;
                        end
                    end
                    24'h200000: begin
                        if (do_load_in) begin
                            out_val <= {61'd0, m_priority_thrs};
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            m_priority_thrs <= write_value_in[2:0];
                            store_done_out <= 1;
                        end
                    end
                    24'h201000: begin
                        if (do_load_in) begin
                            out_val <= {61'd0, s_priority_thrs};
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            s_priority_thrs <= write_value_in[2:0];
                            store_done_out <= 1;
                        end
                    end
                    24'h201004: begin // S claim/complete
                        if (do_load_in) begin
                            out_val <= uart_pending ? `UART_ID : 0;
                            uart_in_service <= uart_pending;
                            uart_pending <= 0;
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            uart_in_service <= 0;
                            store_done_out <= 1;
                        end
                    end
                    default: begin
                        do_load_out <= do_load_in;
                        do_store_out <= do_store_in;
                    end
                endcase
            end

            // ---------------- UART (0x1000000?) ----------------
            8'h10: begin
                if (phy_addr_in[23:4] == 20'h00000) begin
                    unique case (phy_addr_in[3:0])
                        0: begin
                            if (do_load_in) begin
                                UART_regs[`LSR][1:0] <= 0;
                                if(!DLAB)
                                    data_aval <= 0;

                                out_val[7:0] <= DLAB ? DLL : RBR;
                                out_val[63:8] <= 0;
                                load_done_out <= 1;
                            end
                            if (do_store_in) begin
                                if (DLAB) begin
                                    DLL[7:0] <= write_value_in[7:0];
                                end else begin
                                    trans_empty <= 0;
                                    THR[7:0] <= write_value_in[7:0];
                                    UART_regs[`LSR][5] <= 0;
                                    UART_regs[`LSR][6] <= 0;
                                    do_send <= 1;
                                end
                                store_done_out <= 1;
                            end
                        end
                        1: begin
                            if (do_load_in) begin
                                if (DLAB) begin
                                    out_val[7:0] <= DLM;
                                end else begin
                                    out_val[3:0] <= IER;
                                end
                                out_val[63:4] <= 0;
                                load_done_out <= 1;
                            end
                            if (do_store_in) begin
                                if (DLAB) begin
                                    DLM <= write_value_in[7:0];
                                end else begin
                                    IER <= write_value_in[3:0];
                                    trans_empty <= write_value_in[1] && can_send;
                                    data_aval <= write_value_in[0] && UART_regs[`LSR][0];
                                end
                                store_done_out <= 1;
                            end
                        end
                        2: begin
                            if (do_load_in) begin
                                out_val[0] <= ~(trans_empty | data_aval);
                                if(trans_empty)
                                    out_val[3:1] <= 1;
                                else if(data_aval)
                                    out_val[3:1] <= 2;
                                else
                                    out_val[3:1] <= 7;

                                out_val[63:4] <= 0;
                                load_done_out <= 1;
                            end
                            if (do_store_in) begin
                                store_done_out <= 1;
                            end
                        end
                        `LCR: begin
                            if (do_load_in) begin
                                out_val[7:0] <= UART_regs[`LCR];
                                out_val[63:8] <= 0;
                                load_done_out <= 1;
                            end
                            if (do_store_in) begin
                                UART_regs[`LCR][7] <= write_value_in[7];
                                store_done_out <= 1;
                            end
                        end
                        `MCR: begin
                            if (do_load_in) begin
                                out_val[7:0] <= UART_regs[`MCR];
                                out_val[63:8] <= 0;
                                load_done_out <= 1;
                            end
                            if (do_store_in) begin
                                UART_regs[`MCR][3] <= write_value_in[3];
                                store_done_out <= 1;
                            end
                        end
                        `LSR: begin
                            if (do_load_in) begin
                                out_val[6:0] <= UART_regs[`LSR][6:0];
                                out_val[63:7] <= 0;
                                load_done_out <= 1;
                            end
                        end
                        `MSR: begin
                            if (do_load_in) begin
                                out_val[6:0] <= 0;
                                out_val[63:7] <= 0;
                                load_done_out <= 1;
                            end
                        end
                        `SCR: begin
                            if (do_load_in) begin
                                out_val[7:0] <= UART_regs[`SCR];
                                out_val[63:8] <= 0;
                                load_done_out <= 1;
                            end
                            if (do_store_in) begin
                                UART_regs[`SCR] <= write_value_in[7:0];
                                store_done_out <= 1;
                            end
                        end
                        default: begin $display("Illegal UART memory access"); end
                    endcase
                end
            end
            default: begin
            end
        endcase
        end else begin
            do_load_out <= do_load_in;
            do_store_out <= do_store_in;
        end
    end
    if(!reset) begin
        uart_priority <= 0;
        uart_pending <= 0;
        uart_in_service <= 0;
        m_uart_enable <= 0;
        s_uart_enable <= 0;
        m_priority_thrs <= 0;
        s_priority_thrs <= 0;
        old_can_send <= 0;
        old_recv <= 0;
        trans_empty <= 1;
        data_aval <= 0;

        do_load_out <= 0;
        do_store_out <= 0;
        load_done_out <= 0;
        store_done_out <= 0;
        
        
        mtimecmp_new_val <= 0;
        write_mtimecmp <= 0;

        THR <= 0;
        DLL <= 0;
        DLM <= 0;
        IER <= 0;
    end
end


endmodule
