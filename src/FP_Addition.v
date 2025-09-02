`include "Defines.v"
module FP_Addition(clk, v1, v2, out, rounding_mode, reset, done, flags);
parameter BIT_WIDTH = 32;
parameter EXP_W = 8;
parameter MANTISA_W = 23;

input `FP_ARG_WIRE v1, v2;
input wire `FP_ROUNDING_MODE_SIZE rounding_mode;
input wire reset;
output `FP_ARG out;
output reg done;
output reg [4 : 0] flags;
input wire clk;

`FP_ARG temp_reg = 0;
reg [MANTISA_W - 1 : 0] m1, m2;
reg [MANTISA_W + 4 : 0] mantissa_with_implcit_bitGRS = 0;
reg [EXP_W - 1 : 0] exp_delta = 0, final_exp = 0;
reg [MANTISA_W + 4 : 0] em1 = 0, em2 = 0; // em = extended mantissa
reg out_sign = 0;
integer i = 0;
integer i2 = 0;
reg [2 : 0] GRS = 0;
reg S = 0;
reg did_swap = 0;

typedef enum
{
    Idle,
    CheckSpecialCase,
    SetupMantissas,
    CalcSticky,
    ShiftMantissa,
    AddMantissa,
    FixExp,
    HandleCarryAndImplicitBit,
    DoRounding,
    HandleCarryAgain
} FP_Addition_state;

FP_Class #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W)) fv1(v1);
FP_Class #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W)) fv2(v2);

FP_Addition_state calc_state = Idle;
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
        did_swap = 0;
        if(fv1.IsNaN() || fv2.IsNaN()) begin
            if(fv1.IsSignalingNaN() || fv2.IsSignalingNaN())
                flags[`FP_FLG_NV] <= 1;
            out <= fv1.GetQNAN();
            calc_state <= Idle;
        end
        else if((fv1.IsNegativeInfinity() && fv2.IsPositiveInfinity()) || (fv2.IsNegativeInfinity() && fv1.IsPositiveInfinity()))
        begin
            flags[`FP_FLG_NV] <= 1;
            out <= fv1.GetQNAN();
            calc_state <= Idle;
        end
        else if(fv1.IsInfinity()) begin
            out <= v1;
            calc_state <= Idle;
        end
        else if(fv2.IsInfinity()) begin
            out <= v2;
            calc_state <= Idle;
        end else
            calc_state <= SetupMantissas;

        if(GetSign(v1) ^ GetSign(v2)) begin
            if(GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1)))
                out_sign = GetSign(v2);
            else
                out_sign = GetSign(v1);
        end
        else
            out_sign = GetSign(v1);

        if(GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1))) begin
            did_swap = 1;
            temp_reg = v1;
            v1 = v2;
            v2 = temp_reg;
        end
    end
    SetupMantissas: begin
        exp_delta = GetExp(v1) - GetExp(v2);

        if(GetExp(v2) == 0 && exp_delta != 0)
            exp_delta--;

        final_exp = GetExp(v1);

        m1 = GetMantissa(v1);
        m2 = GetMantissa(v2);

        em1[MANTISA_W + 4] = 0;
        em2[MANTISA_W + 4] = 0;
        em1[MANTISA_W + 3] = ~IsSubnormal(v1) && !IsZero(v1);
        em2[MANTISA_W + 3] = ~IsSubnormal(v2) && !IsZero(v2);
        em1[MANTISA_W - 1 + 3 : 3] = m1;
        em2[MANTISA_W - 1 + 3 : 3] = m2;
        em1[2 : 0] = 0;
        em2[2 : 0] = 0;

        S = 0;
    end
    CalcSticky: begin
        for(i2 = 2; $signed(i2) <= $signed({ {(32 - EXP_W){1'b0}}, exp_delta}) && i2 < MANTISA_W + 4 ; i2 = i2 + 1)
        begin
            S |= em2[i2];
        end
    end
    ShiftMantissa: begin
        em2 = em2 >> exp_delta;
        em2[0] = S;
    end
    AddMantissa: begin
        mantissa_with_implcit_bitGRS = GetSign(v1) ~^ GetSign(v2) ? em1 + em2 : em1 - em2;
    end
    FixExp: begin
        if(final_exp == 0 && mantissa_with_implcit_bitGRS[MANTISA_W + 3]) begin
            final_exp = 1;
        end
    end
    HandleCarryAndImplicitBit: begin
        if(mantissa_with_implcit_bitGRS[MANTISA_W + 4]) begin
            if(final_exp == (2 ** EXP_W) - 2) begin
                SetOF(1);
                SetNX(1);
                return HandleOverFlow(rounding_mode, out_sign);
            end
            mantissa_with_implcit_bitGRS = mantissa_with_implcit_bitGRS >> 1 | { {(MANTISA_W+4){1'b0}}, mantissa_with_implcit_bitGRS[0]};
            final_exp = final_exp < ((2 ** EXP_W) - 2) ? final_exp + 1 : final_exp;
        end
        else if(!mantissa_with_implcit_bitGRS[MANTISA_W + 3]) begin
            for(i = 0; mantissa_with_implcit_bitGRS[MANTISA_W + 3] != 1 && final_exp > 0; i = i + 1) begin
                if(final_exp > 1)
                    mantissa_with_implcit_bitGRS = mantissa_with_implcit_bitGRS << 1;
                final_exp = final_exp - 1;
            end
        end
    end
    DoRounding: begin
        GRS = mantissa_with_implcit_bitGRS[2 : 0];
        unique case (rounding_mode)
            `RM_TO_NEAREST_EVEN: begin
                if(GRS > 4) begin
                    mantissa_with_implcit_bitGRS[MANTISA_W + 4 : 3]++;
                end else if(GRS == 4) begin
                    if(mantissa_with_implcit_bitGRS[3])
                        mantissa_with_implcit_bitGRS[MANTISA_W + 4 : 3]++;
                end
            end
            `RM_TOWARDS_ZERO: begin
                // Do nothing
            end
            `RM_ROUND_UP: begin
                if(GRS != 0 && !out_sign) begin
                    mantissa_with_implcit_bitGRS[MANTISA_W + 4 : 3]++;
                end
            end
            `RM_ROUND_DOWN: begin
                if(GRS != 0 && out_sign)
                    mantissa_with_implcit_bitGRS[MANTISA_W + 4 : 3]++;
            end
            `RM_TO_NEAREST_MAX_MAG: begin
                
            end
            default: $display("Rounding mode not implemented %d", rounding_mode);
        endcase
    end
    HandleCarryAgain: begin
        if(mantissa_with_implcit_bitGRS[MANTISA_W + 4]) begin
            if(final_exp == (2 ** EXP_W) - 2) begin
                SetOF(1);
                SetNX(1);
                return HandleOverFlow(rounding_mode, out_sign);
            end
            mantissa_with_implcit_bitGRS = mantissa_with_implcit_bitGRS >> 1;
            final_exp = final_exp < ((2 ** EXP_W) - 2) ? final_exp + 1 : final_exp;
        end

        SetNX(GRS != 0);

        return {out_sign, final_exp, mantissa_with_implcit_bitGRS[MANTISA_W - 1 + 3 : 3]};
    end
    endcase
end

endmodule
