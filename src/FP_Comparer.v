`include "Defines.v"
module FP_Comparer();
parameter BIT_WIDTH = 32;
parameter EXP_W = 8;
parameter MANTISA_W = 23;

`define EM_F em_final[(2 * MANTISA_W) - 1 : MANTISA_W ]
`define EM_F_ROUND em_final[(2 * MANTISA_W) + 1 : MANTISA_W ]
`define EM_F_DIVIDE em3[MANTISA_W + 3 + MANTISA_W : 3 + MANTISA_W]


reg [2:0] rounding_mode = 0;

function static void SetRounding(input reg [2:0] a_round_mode);
    rounding_mode = a_round_mode;
endfunction

function static `FP_ARG AddFP;
input `FP_ARG v1, v2;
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
begin
    did_swap = 0;
    if(IsNaN(v1) || IsNaN(v2)) begin
        if(IsSignalingNaN(v1) || IsSignalingNaN(v2))
            SetNV(1);
        return GetQNAN();
    end
    if((IsNegativeInfinity(v1) && IsPositiveInfinity(v2)) || (IsNegativeInfinity(v2) && IsPositiveInfinity(v1)))
    begin
        SetNV(1);
        return GetQNAN();
    end
    if(IsInfinity(v1))
        return v1;
    if(IsInfinity(v2))
        return v2;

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
    exp_delta = GetExp(v1) - GetExp(v2);

    if(GetExp(v2) == 0 && exp_delta != 0)
        exp_delta--;

    final_exp = GetExp(v1);

    // $display("ED %d, %d , %d", exp_delta, $unsigned(GetExp(v1)), $unsigned(GetExp(v2)));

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

    // $display("Start em1: %b, em2: %b", em1, em2);

    S = 0;
    for(i2 = 2; $signed(i2) <= $signed({ {(32 - EXP_W){1'b0}}, exp_delta}) && i2 < MANTISA_W + 4 ; i2 = i2 + 1)
    begin
        S |= em2[i2];
    end

    em2 = em2 >> exp_delta;
    em2[0] = S;

   //  out_sign = (GetSign(v1) ^ GetSign(v2)) && did_swap ? GetSign(v2) : GetSign(v1);// GreaterThan(AbsoluteValue(v2), AbsoluteValue(v1));

    // $display("out_sign: %0X - %0X - %0X", out_sign, v1, v2);

    // $display("out_sign2: %0X - %0X - %0X", GetSign(v1), GetSign(v2), GetSign(v1) ~^ GetSign(v2));

    mantissa_with_implcit_bitGRS = GetSign(v1) ~^ GetSign(v2) ? em1 + em2 : em1 - em2;

    // $display("After add: %0X, %0X, %0X, %0X, %0X", carry, implicit_bit, final_m, ~IsSubnormal(v1), ~IsSubnormal(v2));

    // $display("post rez: %b, em1: %b, em2: %b", mantissa_with_implcit_bitGRS, em1, em2);

    // $display("exp1: %d - %d", ~IsSubnormal(v1), !IsZero(v1));

    if(final_exp == 0 && mantissa_with_implcit_bitGRS[MANTISA_W + 3]) begin
        final_exp = 1;
    end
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

    GRS = mantissa_with_implcit_bitGRS[2 : 0];
    // $display("shift rez: %b, em1: %b, em2: %b did_swap: %d, RM: %d", mantissa_with_implcit_bitGRS, em1, em2, did_swap, rounding_mode);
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
            // $display("GRS: %d - OS: %d ", GRS, out_sign);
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

    // $display("post round: rez: %b, em1: %b, em2: %b did_swap: %d", mantissa_with_implcit_bitGRS, em1, em2, did_swap);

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
endfunction


function static `FP_ARG SubFP;
input `FP_ARG v1, v2;
`FP_ARG ret = 0;
begin
    v2[BIT_WIDTH - 1] = ~v2[BIT_WIDTH - 1];
    ret = AddFP(v1, v2);
    return ret;
end
endfunction


function static `FP_ARG MultiplyFP;
input `FP_ARG v1, v2;
reg out_sign = 0;
reg [EXP_W - 1 : 0] out_exp = 0;
reg [EXP_W : 0] exp_intermediate = 0;
reg Exp_Overflow = 0;
reg [(2 * MANTISA_W) : 0] em1, em2 = 0;
reg [(2 * MANTISA_W) + 1 : 0] em_final = 0;
reg S = 0;
reg [2 : 0] GRS = 0;
integer i = 0;
reg [EXP_W : 0] exp_shift = 0;
begin
    if(IsSignalingNaN(v1) || IsSignalingNaN(v2))
        SetNV(1);
    if(IsNaN(v1) || IsNaN(v2))
        return GetQNAN();
    if((IsInfinity(v1) && IsZero(v2) || (IsInfinity(v2) && IsZero(v1)))) begin
        SetNV(1);
        return GetQNAN();
    end
    out_sign = GetSign(v1) ^ GetSign(v2);
    if( (IsInfinity(v1) && IsFiniteNumberNonZero(v2))
     || (IsInfinity(v2) && IsFiniteNumberNonZero(v1))
     || (IsInfinity(v1) && IsInfinity(v2)))
        return GetInfinity(out_sign);
    else if(IsZero(v1) || IsZero(v2) || (IsSubnormal(v1) && IsSubnormal(v2)))
        return 0;

    exp_shift = 0;
    exp_intermediate = ((IsSubnormal(v1) ? 1 : { 1'b0, GetExp(v1)}) + (IsSubnormal(v2) ? 1 : { 1'b0, GetExp(v2)}));
    // $display("Exp_im %d" , exp_intermediate);
    if(exp_intermediate <= ((2 ** (EXP_W - 1)) - 1)) begin
        // $display("S CASE");
        if(exp_intermediate + MANTISA_W < ((2 ** (EXP_W - 1)) - 1)) begin
            // SetUF(1);
            // SetNX(1);
            // $display("ZERO!!!");
            // return 0;
        end
        exp_shift = ((2 ** (EXP_W - 1)) - 1) - exp_intermediate + 1;

        // SetUF(1);
        // SetNX(1);

        exp_intermediate = (2 ** (EXP_W - 1)) - 1;
        // $display("SPECIAL case %d ----- ", exp_shift);
    end

    {Exp_Overflow, out_exp} = exp_intermediate - ((2 ** (EXP_W - 1)) - 1);
    if(Exp_Overflow || out_exp == ((2 ** EXP_W) - 1)) begin
        SetOF(1);
        SetNX(1);
        return HandleOverFlow(rounding_mode, out_sign);
    end


    em1[(2 * MANTISA_W) : 0] = 0;
    em2[(2 * MANTISA_W) : 0] = 0;
    em1[MANTISA_W] = ~IsSubnormal(v1) && !IsZero(v1);
    em2[MANTISA_W] = ~IsSubnormal(v2) && !IsZero(v2);
    em1[MANTISA_W - 1 : 0] = GetMantissa(v1);
    em2[MANTISA_W - 1 : 0] = GetMantissa(v2);
    // em1[2 : 0] = 0;
    // em2[2 : 0] = 0;

    em_final = 0;

    em_final[(2 * MANTISA_W) + 1 : 0] = em1 * em2;

    S = 0;
    // S |= |em_final[MANTISA_W - 3 : 0];
    //$display("preshift: %b", em_final);

    for(i = 0; i < ((2 * MANTISA_W) + 1) && !S && i < exp_shift; i = i + 1) begin
        S |= em_final[i];
    end

    if(exp_shift != 0) begin
        em_final = em_final >> exp_shift;
        // $display("EMF: %b ES: %d", em_final, exp_shift);
    end

    //$display("postshift: %b", em_final);

    // em_final = em_final >> MANTISA_W;

    // $display("post_sticky: %b", em_final);

    if(em_final[(2 * MANTISA_W) + 1]) begin
        S = em_final[0];
        em_final = em_final >> 1;
        em_final[MANTISA_W - 2] |= S;
        // $display("COMPARE: %d - %d", out_exp, ((2 ** EXP_W) - 1));
        if(out_exp < ((2 ** EXP_W) - 1) - 1) begin
            out_exp++;
        end else begin
            SetOF(1);
            SetNX(1);
            return HandleOverFlow(rounding_mode, out_sign);
        end
    end

    if((IsSubnormal(v1) || IsSubnormal(v2)) && !em_final[2 * MANTISA_W]) begin
        for(i = 0; !em_final[2 * MANTISA_W] && out_exp > 0; i = i + 1) begin
            if(out_exp > 1)
                em_final = em_final << 1;
            out_exp--;
        end
        // $display("SHIFTING left cond: %b", !em_final[2 * MANTISA_W] && |em_final[MANTISA_W - 1 : 0]);
    end

    S |= |em_final[MANTISA_W - 3 : 0];
    // $display("S: %b", S);
    em_final[MANTISA_W - 3] = S;

    if(out_exp == 0 && em_final[2 * MANTISA_W])
        out_exp++;

    // $display("Exp: %d em: %b, em1: %b, em2: %b EM_F: %b", out_exp, em_final, em1, em2, `EM_F);

    GRS = em_final[MANTISA_W - 1 : MANTISA_W - 3];

    // $display("GRS: %d EMFR: %b", GRS, `EM_F_ROUND);
    // $display("shift rez: %b, em1: %b, em2: %b did_swap: %d, RM: %d", mantissa_with_implcit_bitGRS, em1, em2, did_swap, rounding_mode);
    unique case (rounding_mode)
        `RM_TO_NEAREST_EVEN: begin
            if(GRS > 4) begin
                `EM_F_ROUND++;
            end else if(GRS == 4) begin
                // $display("round check %b", em_final[MANTISA_W]);
                if(em_final[MANTISA_W])
                    `EM_F_ROUND++;
            end
        end
        `RM_TOWARDS_ZERO: begin
            // Do nothing
        end
        `RM_ROUND_UP: begin
            // $display("GRS: %d - OS: %d ", GRS, out_sign);
            if(GRS != 0 && !out_sign) begin
                `EM_F_ROUND++;
            end
        end
        `RM_ROUND_DOWN: begin
            if(GRS != 0 && out_sign)
                `EM_F_ROUND++;
        end
        `RM_TO_NEAREST_MAX_MAG: begin
            
        end
        default: $display("Multiplication rounding mode not implemented %d", rounding_mode);
    endcase

    // $display("EMFR: %b", `EM_F_ROUND);
    if(out_exp == 0 && em_final[2 * MANTISA_W])
        out_exp++;

    if(em_final[(2 * MANTISA_W) + 1]) begin
        em_final = em_final >> 1;
        if(out_exp < ((2 ** EXP_W) - 1) - 1) begin
            out_exp++;
        end else begin
            SetOF(1);
            SetNX(1);
            return HandleOverFlow(rounding_mode, out_sign);
        end
    end

    SetUF(out_exp == 0 && GRS != 0);
    SetNX(GRS != 0);

    return {out_sign, out_exp, `EM_F};
end
endfunction


function static `FP_ARG DivideFP;
input `FP_ARG v1, v2;
reg out_sign;
reg [EXP_W : 0] exp_intermediate = 0, ei2 = 0, ec1 = 0, ec2 = 0;
reg [(3 * MANTISA_W) + 1 + 3 : 0] em1, em2, em3;
reg S = 0;
reg [2 : 0] GRS = 0;
integer i = 0;
begin
    out_sign = GetSign(v1) ^ GetSign(v2);
    if (IsZero(v2)) begin
        if(IsZero(v1)) begin
            SetNV(1);
            return GetQNAN();
        end else if(IsFiniteNumberNonZero(v1)) begin
            SetDZ(1);
            return GetInfinity(out_sign);
        end
    end
    if(IsInfinity(v1) && IsInfinity(v2)) begin
        SetNV(1);
        return GetQNAN();
    end
    if(IsSignalingNaN(v1) || IsSignalingNaN(v2))
        SetNV(1);
    if(IsNaN(v1) || IsNaN(v2))
        return GetQNAN();
    if(IsFiniteNumber(v1) && IsInfinity(v2))
        return 0;
    if(IsFiniteNumber(v2) && IsInfinity(v1))
        return GetInfinity(out_sign);

    ei2 = 0;
    ec1 = IsSubnormal(v1) ? { {EXP_W{1'b0}}, 1'b1} : { 1'b0, GetExp(v1) };
    ec2 = IsSubnormal(v2) ? { {EXP_W{1'b0}}, 1'b1} : { 1'b0, GetExp(v2) };
    exp_intermediate =($signed(ec1) - $signed(ec2)) + (2 ** (EXP_W - 1) - 1);
    if(ec1 > ec2 && (exp_intermediate > ((2 ** (EXP_W)) - 1))) begin
        SetOF(1);
        SetNX(1);
        return HandleOverFlow(rounding_mode, out_sign);
    end

    $display("preEI: %d", $signed(exp_intermediate));
    if($signed(exp_intermediate) <= 0) begin
        ei2 = (~exp_intermediate) + 2;
        exp_intermediate = 0;
        SetUF(1);
        SetNX(1);
        if(ei2 >= MANTISA_W + 3)
            ei2 = MANTISA_W + 3;
    end

    $display("EI: %d", exp_intermediate);

    em1 = 0;
    em2 = 0;
    em3 = 0;
    em1[3 * MANTISA_W + 3] = ~IsSubnormal(v1) && !IsZero(v1);
    em2[MANTISA_W] = ~IsSubnormal(v2) && !IsZero(v2);
    em1[3 * MANTISA_W - 1 + 3 : (2 * MANTISA_W) + 3] = GetMantissa(v1);
    em2[MANTISA_W - 1 : 0] = GetMantissa(v2);

    em3 = em1 / em2;

    S = ((em1 % em2) != 0);

    //S = |em3[MANTISA_W - 2 : 0];

    for(i = 3; i < ei2 && !S; i = i + 1) begin
        S |= em3[i + MANTISA_W];
    end

    em3 = em3 >> ei2;
    //S = |em3[MANTISA_W - 2 : 0];
    //em3[MANTISA_W - 2] = S;

    $display("em3: %b", em3);

`define IMPLICIT_BIT_DIV (2 * MANTISA_W) + 3

    if(!em3[`IMPLICIT_BIT_DIV]) begin
        for(i = 0; !em3[`IMPLICIT_BIT_DIV] && exp_intermediate[EXP_W - 1 : 0] > 0; i = i + 1) begin
            if(exp_intermediate[EXP_W - 1 : 0] > 1)
                em3 = em3 << 1;
            exp_intermediate[EXP_W - 1 : 0]--;
        end
        // $display("SHIFTING left cond: %b", !em_final[2 * MANTISA_W] && |em_final[MANTISA_W - 1 : 0]);
    end

    S = |em3[MANTISA_W - 1 : 0];

    em3[MANTISA_W] = S;

    GRS = em3[2 + MANTISA_W : MANTISA_W];

    $display("em1: %b, em2: %b em3: %b GRS: %d ei2: %d", em1, em2, em3, GRS, ei2);

    unique case (rounding_mode)
        `RM_TO_NEAREST_EVEN: begin
            if(GRS > 4) begin
                `EM_F_DIVIDE++;
            end else if(GRS == 4) begin
                // $display("round check %b", em_final[MANTISA_W]);
                if(em3[3 + MANTISA_W])
                    `EM_F_DIVIDE++;
            end
        end
        `RM_TOWARDS_ZERO: begin
            // Do nothing
        end
        `RM_ROUND_UP: begin
            // $display("GRS: %d - OS: %d ", GRS, out_sign);
            if(GRS != 0 && !out_sign) begin
                `EM_F_DIVIDE++;
            end
        end
        `RM_ROUND_DOWN: begin
            if(GRS != 0 && out_sign)
                `EM_F_DIVIDE++;
        end
        `RM_TO_NEAREST_MAX_MAG: begin
            
        end
        default: $display("Division rounding mode not implemented %d", rounding_mode);
    endcase

    SetUF(exp_intermediate[EXP_W - 1 : 0] == 0 && GRS != 0);
    SetNX(GRS != 0);

    return {out_sign, exp_intermediate[EXP_W - 1 : 0], em3[(2 * MANTISA_W) - 1 + 3 : 3 + MANTISA_W]};
end
endfunction

function IsFiniteNumberNonZero(`FP_ARG v1);
    return !IsInfinity(v1) && !IsNaN(v1) && !IsZero(v1);
endfunction

function IsFiniteNumber(`FP_ARG v1);
    return !IsInfinity(v1) && !IsNaN(v1);
endfunction

function `FP_ARG HandleOverFlow(input reg [2:0] a_round_mode, reg sign);
unique case (a_round_mode)
    `RM_TO_NEAREST_EVEN: begin
       return GetInfinity(sign);
    end
    `RM_TOWARDS_ZERO: begin
        return GetLargestFiniteNumber(sign);
    end
    `RM_ROUND_UP: begin
        if(!sign)
            return GetInfinity(0);
        else
            return GetLargestFiniteNumber(1);
    end
    `RM_ROUND_DOWN: begin
        if(sign)
            return GetInfinity(1);
        else
            return GetLargestFiniteNumber(0);
    end
    `RM_TO_NEAREST_MAX_MAG: begin
        return 0; // FIX
    end
    default: $display("Rounding mode not implemented %d", rounding_mode);
endcase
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

function `FP_ARG FP_SQRT;
input `FP_ARG value;
begin

end
endfunction

function `FP_ARG GetInfinity(input reg sign);
    return { sign, {EXP_W{1'b1}}, {(MANTISA_W){1'b0}} };
endfunction

function `FP_ARG GetLargestFiniteNumber(input reg sign);
    return { sign, {(EXP_W - 1){1'b1}}, 1'b0, {(MANTISA_W){1'b1}} };
endfunction

function `FP_ARG GetSNAN();
    return { 1'b0, {EXP_W{1'b1}},  2'b01, {(MANTISA_W - 2){1'b0}}};
endfunction

function `FP_ARG GetQNAN();
    return { 1'b0, {EXP_W{1'b1}}, 2'b10, {(MANTISA_W - 2){1'b0}}};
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

function IsSignalingNaN(`FP_ARG v1);
    return (GetExp(v1) == (2 ** EXP_W) - 1) && (GetMantissa(v1) != 0) && !GetMantissa(v1)[MANTISA_W - 1];
endfunction

function IsQuietNaN(`FP_ARG v1);
    return (GetExp(v1) == (2 ** EXP_W) - 1) && (GetMantissa(v1) != 0) && GetMantissa(v1)[MANTISA_W - 1];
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
