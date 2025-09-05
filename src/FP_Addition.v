`include "Defines.v"
module FP_Addition(clk, vi1, vi2, out, rounding_mode, reset, done, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = MANTISA_W + EXP_W + 1;

input `FP_ARG_WIRE vi1, vi2;
input wire `FP_ROUNDING_MODE_SIZE rounding_mode;
input wire reset;
output `FP_ARG out;
output reg done;
output reg [4 : 0] flags;
input wire clk;

`define INC_MANTISSA mantissa_with_implcit_bitGRS[MANTISA_W + 4 : 3] <= mantissa_with_implcit_bitGRS[MANTISA_W + 4 : 3] + 1;

reg [MANTISA_W + 4 : 0] mantissa_with_implcit_bitGRS = 0;
reg [EXP_W - 1 : 0] exp_delta = 0, final_exp = 0;
reg [MANTISA_W + 4 : 0] em1 = 0, em2 = 0; // em = extended mantissa
reg out_sign = 0;
integer i = 0;
integer i2 = 0;
wire [2 : 0] GRS;
reg S = 0;
`FP_ARG v1, v2;

assign GRS = mantissa_with_implcit_bitGRS[2 : 0];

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
FP_Comparer #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W), .BIT_WIDTH(BIT_WIDTH)) comp();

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

        if(fv1.GetSign() ^ fv2.GetSign()) begin
            if(comp.GreaterThan(fv2.AbsoluteValue(), fv1.AbsoluteValue()))
                out_sign <= fv2.GetSign();
            else
                out_sign <= fv1.GetSign();
        end
        else
            out_sign <= fv1.GetSign();

        if(comp.GreaterThan(fv2.AbsoluteValue(), fv1.AbsoluteValue())) begin
            v1 <= vi2;
            v2 <= vi1;
        end
        else begin
            v1 <= vi1;
            v2 <= vi2;
        end
    end
    SetupMantissas: begin
        if(fv2.GetExp() == 0 && exp_delta != 0)
            exp_delta <= fv1.GetExp() - fv2.GetExp() - 1;
        else
            exp_delta <= fv1.GetExp() - fv2.GetExp();

        final_exp <= fv1.GetExp();

        em1[MANTISA_W + 4] <= 0;
        em2[MANTISA_W + 4] <= 0;
        em1[MANTISA_W + 3] <= ~fv1.IsSubnormal() && !fv1.IsZero();
        em2[MANTISA_W + 3] <= ~fv2.IsSubnormal() && !fv2.IsZero();
        em1[MANTISA_W - 1 + 3 : 3] <= fv1.GetMantissa();
        em2[MANTISA_W - 1 + 3 : 3] <= fv2.GetMantissa();
        em1[2 : 0] <= 0;
        em2[2 : 0] <= 0;

        S <= 0;
        i2 <= 2;
        calc_state <= CalcSticky;
    end
    CalcSticky: begin
        if($signed(i2) <= $signed({ {(32 - EXP_W){1'b0}}, exp_delta}) && i2 < MANTISA_W + 4 && !S) begin
            S <= S | em2[i2];
            i2 <= i2 + 1;
        end else
            calc_state <= ShiftMantissa;
    end
    ShiftMantissa: begin
        em2 <= em2 >> exp_delta;
        em2[0] <= S;
        calc_state <= AddMantissa;
    end
    AddMantissa: begin
        mantissa_with_implcit_bitGRS <= fv1.GetSign() ~^ fv2.GetSign() ? em1 + em2 : em1 - em2;
        calc_state <= FixExp;
    end
    FixExp: begin
        if(final_exp == 0 && mantissa_with_implcit_bitGRS[MANTISA_W + 3]) begin
            final_exp <= 1;
        end
        calc_state <= HandleCarryAndImplicitBit;
    end
    HandleCarryAndImplicitBit: begin
        if(mantissa_with_implcit_bitGRS[MANTISA_W + 4]) begin
            if(final_exp == (2 ** EXP_W) - 2) begin
                flags[`FP_FLG_OF] <= 1;
                flags[`FP_FLG_NX] <= 1;
                out <= HandleOverFlow(rounding_mode, out_sign);
                calc_state <= Idle;
            end else begin
                mantissa_with_implcit_bitGRS <= mantissa_with_implcit_bitGRS >> 1 | { {(MANTISA_W+4){1'b0}}, mantissa_with_implcit_bitGRS[0]};
                final_exp <= final_exp < ((2 ** EXP_W) - 2) ? final_exp + 1 : final_exp;
            end
        end
        else if(!mantissa_with_implcit_bitGRS[MANTISA_W + 3]) begin
            for(i = 0; mantissa_with_implcit_bitGRS[MANTISA_W + 3] != 1 && final_exp > 0; i = i + 1) begin
                if(final_exp > 1)
                    mantissa_with_implcit_bitGRS <= mantissa_with_implcit_bitGRS << 1;
                final_exp <= final_exp - 1;
            end
        end
        calc_state <= DoRounding;
    end
    DoRounding: begin
        unique case (rounding_mode)
            `RM_TO_NEAREST_EVEN: begin
                if(GRS > 4) begin
                    `INC_MANTISSA
                end else if(GRS == 4) begin
                    if(mantissa_with_implcit_bitGRS[3])
                        `INC_MANTISSA
                end
            end
            `RM_TOWARDS_ZERO: begin
                // Do nothing
            end
            `RM_ROUND_UP: begin
                if(GRS != 0 && !out_sign)
                    `INC_MANTISSA
            end
            `RM_ROUND_DOWN: begin
                if(GRS != 0 && out_sign)
                    `INC_MANTISSA
            end
            `RM_TO_NEAREST_MAX_MAG: begin
                
            end
            default: $display("Rounding mode not implemented %d", rounding_mode);
        endcase
        calc_state <= HandleCarryAgain;
    end
    HandleCarryAgain: begin
        if(mantissa_with_implcit_bitGRS[MANTISA_W + 4]) begin
            if(final_exp == (2 ** EXP_W) - 2) begin
                flags[`FP_FLG_OF] <= 1;
                flags[`FP_FLG_NX] <= 1;
                out <= HandleOverFlow(rounding_mode, out_sign);
            end else begin
                mantissa_with_implcit_bitGRS <= mantissa_with_implcit_bitGRS >> 1;
                final_exp <= final_exp < ((2 ** EXP_W) - 2) ? final_exp + 1 : final_exp;
            end
        end

        flags[`FP_FLG_NX] <= GRS != 0;

        out <= {out_sign, final_exp, mantissa_with_implcit_bitGRS[MANTISA_W - 1 + 3 : 3]};
        calc_state <= Idle;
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
