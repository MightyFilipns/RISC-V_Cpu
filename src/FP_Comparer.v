`include "Defines.v"
module FP_Comparer();
parameter BIT_WIDTH = 32;
parameter EXP_W = 8;
parameter MANTISA_W = 23;

`define FP_ARG reg [BIT_WIDTH - 1 : 0]

reg [2:0] rounding_mode = 0; 

function static void SetRounding(input reg [2:0] a_round_mode);
    rounding_mode <= a_round_mode;
endfunction

function static `FP_ARG AddFP;
input `FP_ARG v1, v2;
`FP_ARG temp_reg = 0;
reg [MANTISA_W - 1 : 0] m1, m2;
reg [MANTISA_W + 3 : 0] mantissa_with_implcit_bitGRS = 0;
reg [EXP_W - 1 : 0] exp_delta = 0, final_exp = 0;
reg [MANTISA_W + 4 : 0] em1 = 0, em2 = 0; // em = extended mantissa
reg carry = 0, out_sign = 0;
integer i = 0;
integer i2 = 0;
reg [2 : 0] GRS = 0;
reg S = 0;
begin
    if(GetSign(v1) ^ GetSign(v2)) begin
        if(GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1)))
            out_sign = GetSign(v2);
        else
            out_sign = GetSign(v1);
    end
    else
        out_sign = GetSign(v1);

    if(GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1))) begin
        temp_reg = v1;
        v1 = v2;
        v2 = temp_reg;
    end
    exp_delta = GetExp(v1) - GetExp(v2);

    if(GetExp(v2) == 0 && exp_delta != 0)
        exp_delta--;

    final_exp = GetExp(v1);

    // $display("ED %d, %d , %d", exp_delta, $unsigned(GetExp(v1)), $unsigned(GetExp(v2)));

    m1 = GetMantissa(v1);
    m2 = GetMantissa(v2);

    em1[MANTISA_W + 3] = ~IsSubnormal(v1);
    em2[MANTISA_W + 3] = ~IsSubnormal(v2);
    em1[MANTISA_W - 1 + 3 : 3] = m1;
    em2[MANTISA_W - 1 + 3 : 3] = m2;
    em1[2 : 0] = 0;
    em2[2 : 0] = 0;

    // $display("Start em1: %b, em2: %b", em1, em2);

    S = 0;
    for(i2 = 0; $signed(i2) < $signed({ {(32 - EXP_W){1'b0}}, exp_delta}) && i2 < MANTISA_W + 4 ; i2 = i2 + 1)
    begin
        S |= em2[i2];
    end

    em2 = em2 >> exp_delta;
    em2[0] = S;

   //  out_sign = (GetSign(v1) ^ GetSign(v2)) && did_swap ? GetSign(v2) : GetSign(v1);// GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1));

    // $display("out_sign: %0X - %0X - %0X", out_sign, v1, v2);

    // $display("out_sign2: %0X - %0X - %0X", GetSign(v1), GetSign(v2), GetSign(v1) ~^ GetSign(v2));

    {carry, mantissa_with_implcit_bitGRS} = GetSign(v1) ~^ GetSign(v2) ? em1 + em2 : em1 - em2;

    // $display("After add: %0X, %0X, %0X, %0X, %0X", carry, implicit_bit, final_m, ~IsSubnormal(v1), ~IsSubnormal(v2));

    if(carry) begin
        mantissa_with_implcit_bitGRS = mantissa_with_implcit_bitGRS >> 1;
        final_exp = final_exp < ((2 ** EXP_W) - 1) ? final_exp + 1 : final_exp;
        // - SetOF(1);
        // SET overflow flag
    end
    else if(!mantissa_with_implcit_bitGRS[MANTISA_W + 3]) begin
        for(i = 0; mantissa_with_implcit_bitGRS[MANTISA_W + 3] != 1 && final_exp > 0; i = i + 1) begin
            if(final_exp > 1)
                mantissa_with_implcit_bitGRS = mantissa_with_implcit_bitGRS << 1;
            final_exp = final_exp - 1;
            // $display("SHITFING!!! %d", final_exp);
        end
    end

    GRS = mantissa_with_implcit_bitGRS[2 : 0];
    // $display("GRS: %b, em1: %b, em2: %b", GRS, em1, em2);
    unique case (rounding_mode)
        `RM_TO_NEAREST_EVEN: begin
            if(GRS > 4) begin
                mantissa_with_implcit_bitGRS[MANTISA_W + 3 : 3]++;
            end else if(GRS == 4) begin
                if(mantissa_with_implcit_bitGRS[3])
                    mantissa_with_implcit_bitGRS[MANTISA_W + 3 : 3]++;
            end
        end
    endcase

    SetNX(GRS != 0);

    return {out_sign, final_exp, mantissa_with_implcit_bitGRS[MANTISA_W - 1 + 3 : 3]};
end
endfunction

function static `FP_ARG SubFP;
input `FP_ARG v1, v2;
`FP_ARG ret = 0;
begin
    v2[BIT_WIDTH - 1] = ~v2[BIT_WIDTH - 1];
    ret = AddFP(v1, v2);
    //if(GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1)))
        //ret[BIT_WIDTH - 1] = ~ret[BIT_WIDTH - 1];
    return ret;
end
endfunction

function `FP_ARG AbsoluteValue(`FP_ARG val);
    return val & {1'b0, {BIT_WIDTH-1{1'b1}}}; // Set the sign to zero
endfunction


function ComapreVals(`FP_ARG v1, `FP_ARG v2);
    if(IsZero(v1) && IsZero(v2)) // -0 and +0 are equal to eachother
        return 1;
    if(GetSign(v1) != GetSign(v1))
        return 0;
    if(IsNaN(v1) || IsNaN(v2)) // NaN is not equal to anything even to itself
        return 0;
    if(IsSubnormal(v1) || IsSubnormal(v2)) // TODO: properly handle subnormal numbers
        return 0;
    return GetMantissa(v1) == GetMantissa(v2);
endfunction


// returns v1 > v2  -1  -2
function GreaterThan(`FP_ARG v1, `FP_ARG v2);
    if(IsZero(v1) & IsZero(v2))
        return 0;
    if(IsNaN(v1) || IsNaN(v2)) // NaN is not equal to anything even to itself
        return 0;

    if(GetSign(v1) == GetSign(v2)) begin
        if(GetExp(v1) == GetExp(v2)) begin
            if(GetMantissa(v1) == GetMantissa(v2))
                return 0;
            else
                return (GetMantissa(v1) > GetMantissa(v2)) ^ ShouldInvert(v1, v2);
        end else
            return (GetExp(v1) > GetExp(v2)) ^ ShouldInvert(v1 ,v2);
    end else
        return GetSign(v1) < GetSign(v2);
endfunction

function ShouldInvert(`FP_ARG v1, `FP_ARG v2);
    return GetSign(v1) & GetSign(v2);
endfunction

function GetSign(`FP_ARG v1);
    return v1[BIT_WIDTH - 1];
endfunction

function [EXP_W - 1 : 0] GetExp(`FP_ARG v1);
    return v1[MANTISA_W + EXP_W - 1 : MANTISA_W];
endfunction

function [MANTISA_W -1 : 0] GetMantissa(`FP_ARG v1);
    return v1[MANTISA_W - 1 : 0];
endfunction

function IsNaN(`FP_ARG v1);
    return (GetExp(v1) == (2 ** EXP_W) - 1) && (GetMantissa(v1) != 0);
endfunction

function IsInfinity(`FP_ARG v1);
    return (GetExp(v1) == (2 ** EXP_W) - 1) && (GetMantissa(v1) == 0);
endfunction

function IsPositiveInfinity(`FP_ARG v1);
    return (GetExp(v1) == (2 ** EXP_W) - 1) && (GetMantissa(v1) == 0) && (GetSign(v1) == 0);
endfunction

function IsNegativeInfinity(`FP_ARG v1);
    return (GetExp(v1) == (2 ** EXP_W) - 1) && (GetMantissa(v1) == 0) && (GetSign(v1) == 1);
endfunction

function IsSubnormal(`FP_ARG val);
    return (GetExp(val) == 0) && (GetMantissa(val) != 0);
endfunction

function IsZero(`FP_ARG val);
    return (GetExp(val) == 0) && (GetMantissa(val) == 0);
endfunction

endmodule
