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
output reg write_mtimecmp
);

reg [7:0] UART_regs [8];

reg inited = 0;

reg [7:0] RBR = 0;
reg [7:0] THR = 0;

reg [3:0] IER = 0;

reg [7:0] DLL = 0;
reg [7:0] DLM = 0;

reg [3:0] IIR = 0;
// reg [0:0] FCR = 0;

`define LCR 3
`define MCR 4
`define LSR 5
`define MSR 6
`define SCR 7

wire DLAB = UART_regs[`LCR][7];

always_ff @(posedge clock) begin

    if (!inited) begin
        inited <= 1;
        UART_regs[`LCR] <= 8'b00000011;
        UART_regs[`MCR] <= 0;
        UART_regs[`LSR] <= 0;
        // UART_regs[`MSR] <= 0;
        UART_regs[`SCR] <= 0;
    end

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
        unique casez (phy_addr_in)
            64'h40004000: begin
                // TODO: implement regs
            end
            64'h4000BFF8: begin /*MTIME*/
                if (do_load_in) begin
                    out_val <= MTIME;
                    load_done_out <= 1;
                end
            end
            64'h40004000: begin  /*MTIMECMP*/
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
            64'h1000000?: begin
                // UART
                unique case (phy_addr_in[3:0])
                    0: begin
                        if (do_load_in) begin
                            // Update LSR

                            out_val[7:0] <= RBR;
                            out_val[63:8] <= 0;
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            // Schedule for sending

                            THR[7:0] <= write_value_in[7:0];
                            store_done_out <= 1;
                        end
                    end
                    1: begin
                        if (do_load_in) begin
                            out_val[3:0] <= IER;
                            out_val[63:5] <= 0;
                            load_done_out <= 1;
                        end
                        if (do_store_in) begin
                            IER <= write_value_in[3:0];
                            store_done_out <= 1;
                        end
                    end
                    2: begin
                        if (do_load_in) begin
                            out_val[3:0] <= IIR;
                            out_val[63:4] <= 0;
                            load_done_out <= 1;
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
                            // TODO: loopback
                            // UART_regs[`MCR][4:3] <= write_value_in[4:3];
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
                    // This entire regiser is effectievly optional and useless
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
                endcase
            end
            default: begin
                do_load_out <= do_load_in;
                do_store_out <= do_store_in;
            end
        endcase
    end
end


endmodule
