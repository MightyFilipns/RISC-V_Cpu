module DataCache(
    input  wire         clock,
    output wire         hit,
    input  wire [27:0]  phy_addr,
    output wire [127:0] out_data,
    input  wire         reset,
    input  wire [127:0]  data_in,    // store: value in the LOW bits; fill: full 128-bit line
    input  wire         update,
    input  wire         fill,       // 1 = replace whole line (refill from RAM), 0 = store merge
    input  wire [6:0]   DataSize,    // 8, 16, 32, 64,
    input  wire [127:0] fill_data
);

reg  [143:0] cache_out;
wire [143:0] cache_in;

reg [6:0] datasize_int = 0;
reg [27:0] addr_int = 0;

`define DATA  127:0
`define TAG   141:128
`define VALID 142
`define DIRTY 143

wire [9:0]  cache_index = phy_addr[13:4];
wire [13:0] addr_tag    = addr_int[27:14];

assign hit      = cache_out[`TAG] == addr_tag && cache_out[`VALID];
assign out_data = cache_out[`DATA] >> {addr_int[3:0], 3'b000};

reg [15:0] be_base;
 always_comb
     case (datasize_int)
         8:       be_base = 16'h0001;
         16:      be_base = 16'h0003;
         32:      be_base = 16'h000F;
         default: be_base = 16'h00FF;
     endcase
 wire [15:0]  be      = be_base << addr_int[3:0];
 wire [127:0] shifted = data_in << {addr_int[3:0], 3'b000};
 wire [127:0] merged;
 for (genvar i = 0; i < 16; i++) begin : g_merge
     assign merged[8*i +: 8] = be[i] ? shifted[8*i +: 8] : cache_out[8*i +: 8];
 end

assign cache_in[`DATA]  = fill ? fill_data : merged;
assign cache_in[`TAG]   = addr_tag;
assign cache_in[`VALID] = 1'b1;
assign cache_in[`DIRTY] = ~fill;   // a store makes the line dirty, a fill makes it clean

(* ram_style = "block" *) reg [143:0] mem [0:1023];
initial for (int i = 0; i < 1024; i++) mem[i] = '0;

// Write is pipelined: the line is captured first, then written from registers.
// CPU_Top's cool_down keeps the next access well past the 2-cycle write delay.
reg         wr_en   = 0;
reg [9:0]   wr_idx  = 0;
reg [143:0] wr_line = 0;

always_ff @(posedge clock) begin
    datasize_int <= DataSize;
    addr_int <= phy_addr;

    wr_en   <= update;
    wr_idx  <= addr_int[13:4];
    wr_line <= cache_in;

    if (wr_en)
        mem[wr_idx] <= wr_line;
    cache_out <= mem[cache_index];
end
endmodule