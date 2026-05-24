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

always_ff @(posedge clock) begin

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
        unique case (phy_addr_in)
            64'h200BFF8: begin /*MTIME*/
                if (do_load_in) begin
                    out_val <= MTIME;
                    load_done_out <= 1;
                end
            end
            64'h2004000: begin  /*MTIMECMP*/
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
            default: begin
                do_load_out <= do_load_in;
                do_store_out <= do_store_in;
            end
        endcase
    end
end


endmodule
