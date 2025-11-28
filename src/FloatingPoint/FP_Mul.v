`include "Defines.v"
module FP_Mul(clk, v1, v2, out, rounding_mode, reset, done, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = MANTISA_W + EXP_W + 1;
localparam E_BIAS = ((2 ** (EXP_W - 1)) - 1);

input `FP_ARG_WIRE v1, v2;
input wire `FP_ROUNDING_MODE_SIZE rounding_mode;
input wire reset;
output `FP_ARG out;
output reg done;
output reg [4 : 0] flags;
input wire clk;

reg out_sign = 0;
reg [EXP_W - 1 : 0] out_exp = 0;
reg [EXP_W : 0] exp_intermediate = 0;
reg Exp_Overflow = 0;
reg [(2 * MANTISA_W) : 0] em1, em2 = 0;
reg [(2 * MANTISA_W) + 1 : 0] em_final = 0;
reg S = 0;
integer i = 0;
reg [EXP_W : 0] exp_shift = 0;

wire [2 : 0] GRS;

assign GRS = em_final[MANTISA_W - 1 : MANTISA_W - 3];

typedef enum
{
    Idle,
    CheckSpecialCase,
    ExpHandle,
    CalcExp,
    CheckOverFlow,
    MulMantissas,
    CalcSticky,
    ShiftExp,
    HandleCarry,
    HandleImplicitBit,
    SetStickyBit,
    HandleTransitionToNormalNum,
    DoRounding,
    HandleTransitionToNormalNumAgain,
    HandleCarryAfterRounding,
    SetResult
} FP_Mul_state;

`define EM_F em_final[(2 * MANTISA_W) - 1 : MANTISA_W ]
`define EM_F_ROUND em_final[(2 * MANTISA_W) + 1 : MANTISA_W ]
`define EM_F_ROUND_INC `EM_F_ROUND <= `EM_F_ROUND + 1;

`define EXIT_MUL \
        calc_state <= Idle; \
        done <= 1;
`define HANDLE_OF \
        flags[`FP_FLG_OF] <= 1; \
        flags[`FP_FLG_NX] <= 1; \
        out <= HandleOverFlow(rounding_mode, out_sign); \

FP_Class #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W)) fv1(v1);
FP_Class #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W)) fv2(v2);

FP_Mul_state calc_state = Idle;

always @(posedge clk) begin
    if(reset) begin
        calc_state <= CheckSpecialCase;
        done <= 0;
    end else if(done)
        done <= 0;
    else
    case(calc_state)
    Idle: begin end
    CheckSpecialCase: begin
        if(fv1.IsSignalingNaN() || fv2.IsSignalingNaN() && ~(fv1.IsQuietNaN() || fv1.IsQuietNaN()))
            flags[`FP_FLG_NV] <= 1;
        if(fv1.IsNaN() || fv2.IsNaN()) begin
            out <= fv1.GetQNAN();
            `EXIT_MUL
        end
        else if((fv1.IsInfinity() && fv2.IsZero() || (fv2.IsInfinity() && fv1.IsZero()))) begin
            flags[`FP_FLG_NV] <= 1;
            out <= fv1.GetQNAN();
            `EXIT_MUL
        end
        else if( (fv1.IsInfinity() && fv2.IsFiniteNumberNonZero())
        || (fv2.IsInfinity() && fv1.IsFiniteNumberNonZero())
        || (fv1.IsInfinity() && fv2.IsInfinity())) begin
            out <= fv1.GetInfinity(fv1.GetSign() ^ fv2.GetSign());
            `EXIT_MUL
        end
        else if(fv1.IsZero() || fv2.IsZero() || (fv1.IsSubnormal() && fv2.IsSubnormal())) begin
            out <= 0;
            `EXIT_MUL
        end else
            calc_state <= ExpHandle;

        if(fv1.IsSubnormal() && fv2.IsSubnormal()) begin
            flags[`FP_FLG_UF] <= 1;
            flags[`FP_FLG_NX] <= 1;
        end

        out_sign <= fv1.GetSign() ^ fv2.GetSign();
        i <= 0;
        S <= 0;
        em_final <= 0;
        exp_shift <= 0;
        exp_intermediate <= ((fv1.IsSubnormal() ? 1 : { 1'b0, fv1.GetExp()}) + (fv2.IsSubnormal() ? 1 : { 1'b0, fv2.GetExp()}));
    end
    ExpHandle: begin
        if(exp_intermediate <= E_BIAS) begin
            exp_shift <= E_BIAS - exp_intermediate + 1;
            exp_intermediate <= E_BIAS;
        end
        calc_state <= CalcExp;
    end
    CalcExp: begin
        {Exp_Overflow, out_exp} <= exp_intermediate - E_BIAS;
        calc_state <= CheckOverFlow;
    end
    CheckOverFlow: begin
        if(Exp_Overflow || out_exp == ((2 ** EXP_W) - 1)) begin
            `HANDLE_OF
            `EXIT_MUL
        end

        // Set Mantissas
        em1[(2 * MANTISA_W) : MANTISA_W + 1] <= 0;
        em2[(2 * MANTISA_W) : MANTISA_W + 1] <= 0;
        em1[MANTISA_W] <= ~fv1.IsSubnormal() && !fv1.IsZero();
        em2[MANTISA_W] <= ~fv2.IsSubnormal() && !fv2.IsZero();
        em1[MANTISA_W - 1 : 0] <= fv1.GetMantissa();
        em2[MANTISA_W - 1 : 0] <= fv2.GetMantissa();
        calc_state <= MulMantissas;
    end
    MulMantissas: begin
        em_final[(2 * MANTISA_W) + 1 : 0] <= em1 * em2;
        calc_state <= CalcSticky;
    end
    CalcSticky: begin
        if(i < ((2 * MANTISA_W) + 1) && !S && i < exp_shift) begin
            S <= S | em_final[i];
            i <= i + 1;
        end else
            calc_state <= ShiftExp;
    end
    ShiftExp: begin
        if(exp_shift != 0) begin
            em_final <= em_final >> exp_shift;
        end
        calc_state <= HandleCarry;
    end
    HandleCarry: begin
        if(em_final[(2 * MANTISA_W) + 1]) begin
            S <= S | em_final[0];
            em_final <= em_final >> 1;
            // em_final[MANTISA_W - 2] |= S;
            if(out_exp < ((2 ** EXP_W) - 1) - 1) begin
                out_exp <= out_exp + 1;
            end else begin
                `HANDLE_OF
                `EXIT_MUL
            end
        end

        i <= 0;
        calc_state <= HandleImplicitBit;
    end
    HandleImplicitBit: begin
        if((fv1.IsSubnormal() || fv2.IsSubnormal())) begin
            if(!em_final[2 * MANTISA_W] && out_exp > 0) begin
                if(out_exp > 1)
                    em_final <= em_final << 1;
                out_exp <= out_exp - 1;
                i <= i + 1;
            end else
                calc_state <= SetStickyBit;
        end else 
            calc_state <= SetStickyBit;
    end
    SetStickyBit: begin
        em_final[MANTISA_W - 3] <= S | |em_final[MANTISA_W - 3 : 0];
        calc_state <= HandleTransitionToNormalNum;
    end
    HandleTransitionToNormalNum: begin
        if(out_exp == 0 && em_final[2 * MANTISA_W])
            out_exp <= 1;
        calc_state <= DoRounding;
    end
    DoRounding: begin
        unique case (rounding_mode)
            `RM_TO_NEAREST_EVEN: begin
                if(GRS > 4) begin
                    `EM_F_ROUND_INC
                end else if(GRS == 4) begin
                    if(em_final[MANTISA_W])
                        `EM_F_ROUND_INC
                end
            end
            `RM_TOWARDS_ZERO: begin
                // Do nothing
            end
            `RM_ROUND_UP: begin
                if(GRS != 0 && !out_sign) begin
                    `EM_F_ROUND_INC
                end
            end
            `RM_ROUND_DOWN: begin
                if(GRS != 0 && out_sign)
                    `EM_F_ROUND_INC
            end
            `RM_TO_NEAREST_MAX_MAG: begin
                // TODO: implement
            end
            default: $display("Multiplication rounding mode not implemented %d", rounding_mode);
        endcase
        calc_state <= HandleTransitionToNormalNumAgain;
    end
    HandleTransitionToNormalNumAgain: begin
        if(out_exp == 0 && em_final[2 * MANTISA_W])
            out_exp <= 1;
        calc_state <= HandleCarryAfterRounding;
    end
    HandleCarryAfterRounding: begin
        if(em_final[(2 * MANTISA_W) + 1]) begin
            em_final <= em_final >> 1;
            if(out_exp < ((2 ** EXP_W) - 1) - 1) begin
                out_exp <= out_exp + 1;
            end else begin
                `HANDLE_OF
                `EXIT_MUL
            end
        end
        calc_state <= SetResult;
    end
    SetResult: begin
        flags[`FP_FLG_UF] <= out_exp == 0 && GRS != 0;
        flags[`FP_FLG_NX] <= GRS != 0;
        out <= {out_sign, out_exp, `EM_F};
        `EXIT_MUL
    end
    endcase
end

function `FP_ARG HandleOverFlow(input reg [2:0] a_round_mode, reg sign);
unique case (a_round_mode)
    `RM_TO_NEAREST_EVEN: begin
       return fv1.GetInfinity(sign);
    end
    `RM_TOWARDS_ZERO: begin
        return fv1.GetLargestFiniteNumber(sign);
    end
    `RM_ROUND_UP: begin
        if(!sign)
            return fv1.GetInfinity(0);
        else
            return fv1.GetLargestFiniteNumber(1);
    end
    `RM_ROUND_DOWN: begin
        if(sign)
            return fv1.GetInfinity(1);
        else
            return fv1.GetLargestFiniteNumber(0);
    end
    `RM_TO_NEAREST_MAX_MAG: begin
        return 0; // FIX
    end
    default: $display("Rounding mode not implemented %d", rounding_mode);
endcase
endfunction

endmodule
