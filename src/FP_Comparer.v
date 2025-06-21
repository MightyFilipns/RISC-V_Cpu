module FP_Comparer();
parameter BIT_WIDTH = 32;
parameter EXP_W = 8;
parameter MANTISA_W = 23;

`define FP_ARG reg [BIT_WIDTH - 1 : 0]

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
    return v1[ MANTISA_W + EXP_W - 1 : MANTISA_W];
endfunction

function [MANTISA_W -1 : 0] GetMantissa(`FP_ARG v1);
    return v1[MANTISA_W - 1: 0];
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