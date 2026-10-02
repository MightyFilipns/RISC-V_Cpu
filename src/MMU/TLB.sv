module TLB(
    input wire clock,
    input wire[63:0] va,
    output wire [63:0] phys_addr,
    output reg hit,
    input wire reset,

    input wire fetch,
    input wire load,
    input wire store,

    input wire write,
    input wire [43:0] write_ppn,

    input wire flush,
    output wire flushing,

    input wire write_p,
    input wire read_p,
    input wire exe_p
);



reg [8:0] flush_cntr = 0;
reg in_flush = 0;

reg [35:0] dout;
wire [35:0] din;

reg [26:0] phy_addr_int = 0;

wire wre = (write && write_ppn <= 44'h8000) || in_flush;

wire [17:0] VA_TAG = va[38:21];
wire [17:0] TAG = dout[17:0];
wire [14:0] PHY_ADDR = dout[32:18];

wire TLB_X = dout[33];
wire TLB_R = dout[34];
wire TLB_W = dout[35];

wire [8:0] VA_INDEX = va[20:12];

wire [8:0] AD = (in_flush ? flush_cntr : VA_INDEX);

assign flushing = in_flush;
assign phys_addr = {8'd0, 29'd0, phy_addr_int};

assign din[17:0] = VA_TAG;
assign din[32:18] = write_ppn[14:0];
assign din[33] = exe_p;
assign din[34] = read_p;
assign din[35] = write_p;

reg [35:0] mem [0:511];

`define IMPLICATE(a, b) (~a | b)

always_ff @(posedge clock) begin
    if (flush) begin
        in_flush <= 1;
    end
    if (in_flush) begin
        flush_cntr <= flush_cntr + 1;
    end
    if (flush_cntr == 511) begin
        in_flush <= 0;
    end

    hit <= (TAG == VA_TAG &&
                `IMPLICATE(load, TLB_R) &&
                `IMPLICATE(store, TLB_W) &&
                `IMPLICATE(fetch, TLB_X));

    phy_addr_int <= {PHY_ADDR, va[11:0]};
    
    if (wre) begin
        mem[AD] <= in_flush ? 36'b0 : din[35:0];
    end
    dout <= mem[AD];
end

/*
SPX9 #(.READ_MODE(1'b0), .WRITE_MODE(2'b00), .BIT_WIDTH(36), .BLK_SEL(3'b000), .RESET_MODE("SYNC") ) spx9_inst_0 (
    .DO(dout[35:0]),
    .CLK(clock),
    .OCE(1'b0),
    .CE(1'b1),
    .RESET(reset),
    .WRE(wre),
    .BLKSEL(3'b000),
    .AD(AD),
    .DI(in_flush ? 36'b0 : din[35:0])
);
*/
endmodule
