`include "Defines.v"
// `include "FP_Class.v"

module FP_SQRT(clk, done, value, result, reset, flags, rounding_mode);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
localparam signed [EXP_W : 0] E_BIAS = (2 ** (EXP_W - 1)) - 1;
localparam IMPLICIT_BIT = MANTISA_W + 3;
input wire clk;
input wire reset;
input wire [2 : 0] rounding_mode;
input `FP_ARG value;
output reg done = 0;
output `FP_ARG result;
output reg[4 : 0] flags = 0; 
reg signed [EXP_W : 0] exp_intermediate = 0;
reg [63 : 0] em1 = 0, d = 0, c = 0;
integer i = 0;

wire [2 : 0] GRS;

assign GRS = c[2 : 0];

reg rnd_enbl = 0;
wire rnd_done = 0;
`FP_ARG inter_res = 0;

FP_Class #(EXP_W, MANTISA_W) vCls(value);
FP_rounding #(EXP_W, MANTISA_W) rounding_mod
(
    .clk(clk),
    .enable(rnd_enbl),
    .value(inter_res),
    .out_value(result),
    .rounding_mode(rounding_mode),
    .flags(flags),
    .done(rnd_done),
    .GRS(GRS)
);

typedef enum bit[2 : 0]
{
    Idle,
    SpecialValuesCheck,
    Shift_EM_and_D,
    SubnormalFix,
    FixEM,
    CalcSQRT,
    SetSQRTResult,
    SQRTRound
}  FPSQRT_e;

FPSQRT_e calc_state = SpecialValuesCheck;

always @(posedge clk) begin
    if(reset) begin
        done <= 0;
        calc_state <= SpecialValuesCheck;
    end else
    unique case(calc_state)
    Idle: begin /* Do nothing */end
    SpecialValuesCheck: begin
        if(vCls.IsSignalingNaN())
            flags[`FP_FLG_NV] = 1;
        if(vCls.IsPositiveInfinity() || vCls.IsZero()) begin
            result = value;
            done <= 1;
        end else if(vCls.IsNaN()) begin
            result = vCls.GetQNAN();
            done <= 1;
        end else if(vCls.GetSign()) begin
            flags[`FP_FLG_NV] = 1;
            result = vCls.GetQNAN();
            done <= 1;
        end else begin
        done <= 0;
        em1 = 0;
        calc_state <= Shift_EM_and_D;
    end
    end
    Shift_EM_and_D: begin
        d = 1 << 62;
        c = 0;
        em1[MANTISA_W - 1 + 3 : 0 + 3] = vCls.GetMantissa();
        em1[IMPLICIT_BIT] = ~vCls.IsSubnormal() && !vCls.IsZero();
        exp_intermediate <= $signed({ 1'b0, vCls.GetExp()}) - E_BIAS + (vCls.IsSubnormal() ? 1 : 0);
        calc_state <= vCls.IsSubnormal() ? SubnormalFix : FixEM;
    end
    SubnormalFix: begin
        if(!em1[IMPLICIT_BIT]) begin
            em1 = em1 << 1;
            exp_intermediate <= exp_intermediate - 1;
        end else
            calc_state <= FixEM;
    end
    FixEM: begin
        if(exp_intermediate[0]) begin
            em1 = em1 << (1 + MANTISA_W + 3);
        end else begin
            em1 = em1 << (MANTISA_W + 3);
        end
        exp_intermediate <= exp_intermediate >>> 1;
        calc_state <= CalcSQRT;
    end
    CalcSQRT: begin
        for(i = 0; d > em1 && d != 0 && i < MANTISA_W; i = i + 1) begin
            d = d >> 2;
            // $display("SHIFTING D");
        end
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
        c[0] = em1 != 0;  // Sticky Bit
        calc_state <= SetSQRTResult;
    end
    SetSQRTResult: begin
        // flags[`FP_FLG_NX] = GRS != 0;
        inter_res = {1'b0, {exp_intermediate + E_BIAS}[EXP_W - 1 : 0], c[MANTISA_W - 1 + 3 : 3]};
        rnd_enbl <= 1;
        calc_state <= SQRTRound;
        // calc_state <= SpecialValuesCheck;
        // done <= 1;
    end
    SQRTRound: begin
        if(rnd_done) begin
            done <= 1;
            calc_state <= Idle;
            rnd_enbl <= 0;
            // rnd_done <= 0;
        end
    end
    // TODO: Split into block
    
    
    // $display("EM1: %b preEI: %d Exp: %d Bias: %d", em1, exp_intermediate, vCls.GetExp(), E_BIAS);

    // $display("EI1: %d", exp_intermediate);
    
    //$display("EI2: %d", exp_intermediate);
    // split into block

    

    // $display("C1: %b C2: %b C3: %b D: %b EM1: %b", d > em1, d != 0, i < MANTISA_W, d, em1);


    // $display("SQRT D: %b" , d);

    // $display("SQRT rez: %b, EI: %d", c, exp_intermediate);
endcase
end
endmodule
