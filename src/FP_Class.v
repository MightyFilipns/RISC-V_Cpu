`ifndef FP_CLASS_GUARD
`define FP_CLASS_GUARD
`include "Defines.v"
module FP_Class(value);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
input `FP_ARG value;

function static `FP_ARG GetInfinity(input reg sign);
    return {sign, {EXP_W{1'b1}}, {(MANTISA_W){1'b0}} };
endfunction

function static `FP_ARG GetLargestFiniteNumber(input reg sign);
    return { sign, {(EXP_W - 1){1'b1}}, 1'b0, {(MANTISA_W){1'b1}} };
endfunction

function static `FP_ARG GetSNAN();
    return { 1'b0, {EXP_W{1'b1}},  2'b01, {(MANTISA_W - 2){1'b0}}};
endfunction

function static `FP_ARG GetQNAN();
    return { 1'b0, {EXP_W{1'b1}}, 2'b10, {(MANTISA_W - 2){1'b0}}};
endfunction

function `FP_ARG AbsoluteValue();
    return value & {1'b0, {BIT_WIDTH-1{1'b1}}}; // Set the sign to zero
endfunction

function automatic GetSign();
    return value[BIT_WIDTH - 1];
endfunction

function automatic [EXP_W - 1 : 0] GetExp();
    return value[MANTISA_W + EXP_W - 1 : MANTISA_W];
endfunction

function automatic [MANTISA_W - 1 : 0] GetMantissa();
    return value[MANTISA_W - 1 : 0];
endfunction

function automatic IsNaN();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0);
endfunction

function automatic IsSignalingNaN();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0) && !GetMantissa()[MANTISA_W - 1];
endfunction

function automatic IsQuietNaN();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0) && GetMantissa()[MANTISA_W - 1];
endfunction

function automatic IsInfinity();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0);
endfunction

function automatic IsPositiveInfinity();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0) && (GetSign() == 0);
endfunction

function automatic IsNegativeInfinity();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0) && (GetSign() == 1);
endfunction

function automatic IsSubnormal();
    return (GetExp() == 0) && (GetMantissa() != 0);
endfunction

function automatic IsZero();
    return (GetExp() == 0) && (GetMantissa() == 0);
endfunction

function automatic IsFiniteNumberNonZero();
    return !IsInfinity() && !IsNaN() && !IsZero();
endfunction

endmodule
`endif
