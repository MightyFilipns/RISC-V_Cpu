`include "Defines.v"
`include "FP_Class.v"
module FP_SQRT(clk, done, value, result, enabled, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
localparam signed [EXP_W : 0] E_BIAS = (2 ** (EXP_W - 1)) - 1;
input wire clk;
input wire enabled;
output reg done = 0;
input `FP_ARG value;
output `FP_ARG result;
output reg[4 : 0] flags = 0; 
reg signed [EXP_W : 0] exp_intermediate = 0;
reg [63 : 0] em1 = 0, d = 0, c = 0;
integer i = 0;
FP_Class #(EXP_W, MANTISA_W) vCls(value);

always @(posedge clk) begin
if(enabled) begin
    flags = 0;
    if(vCls.IsSignalingNaN())
        flags[`FP_FLG_NV] = 1;

    if(vCls.IsPositiveInfinity() || vCls.IsZero()) begin
        result = value;
        done = 1;
    end else if(vCls.IsNaN()) begin
        result = vCls.GetQNAN();
        done = 1;
    end else if(vCls.GetSign()) begin
        flags[`FP_FLG_NV] = 1;
        result = vCls.GetQNAN();
        done = 1;
    end else begin

    // TODO: Split into block
    em1[MANTISA_W - 1 : 0] = vCls.GetMantissa();
    em1[MANTISA_W] = ~vCls.IsSubnormal() && !vCls.IsZero();
    exp_intermediate = $signed({ 1'b0, vCls.GetExp()}) - E_BIAS;
    
    // $display("EM1: %b preEI: %d Exp: %d Bias: %d", em1, exp_intermediate, vCls.GetExp(), E_BIAS);
    if(exp_intermediate[0]) begin
        em1 = em1 << 1;
    end
    exp_intermediate = exp_intermediate >>> 1;
    // split into block

    i = 0;
    d = 1 << 62;

    em1 = em1 << MANTISA_W;

    // $display("C1: %b C2: %b C3: %b D: %b EM1: %b", d > em1, d != 0, i < MANTISA_W, d, em1);
    for(i = 0; d > em1 && d != 0 && i < MANTISA_W; i = i + 1) begin
        d = d >> 2;
        // $display("SHIFTING D");
    end

    // $display("SQRT D: %b" , d);


    for(i = 0; d != 0 && i < 100; i = i + 1) begin
        // $display("Vcycle: %d, %d, %d", em1, c, d);
        if(em1 >= c + d) begin
            em1 -= c + d;
            c = (c >> 1) + d;
        end else begin
            c = c >> 1;
        end
        d = d >> 2;
    end

    // $display("SQRT rez: %b, EI: %d", c, exp_intermediate);

    result = {1'b0, {exp_intermediate + E_BIAS}[EXP_W - 1 : 0] , c[MANTISA_W - 1 : 0]};
    done = 1;
end
end
end

endmodule
