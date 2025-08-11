`ifndef FP_CLASS_GUARD
`define FP_CLASS_GUARD
`include "Defines.v"
module FP_Class(value);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
input `FP_ARG value;

function `FP_ARG GetInfinity();
    return { GetSign(), {EXP_W{1'b1}}, {(MANTISA_W){1'b0}} };
endfunction

function `FP_ARG GetLargestFiniteNumber();
    return { GetSign(), {(EXP_W - 1){1'b1}}, 1'b0, {(MANTISA_W){1'b1}} };
endfunction

function `FP_ARG GetSNAN();
    return { 1'b0, {EXP_W{1'b1}},  2'b01, {(MANTISA_W - 2){1'b0}}};
endfunction

function `FP_ARG GetQNAN();
    return { 1'b0, {EXP_W{1'b1}}, 2'b10, {(MANTISA_W - 2){1'b0}}};
endfunction

function GetSign();
    return value[BIT_WIDTH - 1];
endfunction

function [EXP_W - 1 : 0] GetExp();
    return value[MANTISA_W + EXP_W - 1 : MANTISA_W];
endfunction

function [MANTISA_W - 1 : 0] GetMantissa();
    return value[MANTISA_W - 1 : 0];
endfunction

function IsNaN();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0);
endfunction

function IsSignalingNaN();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0) && !GetMantissa()[MANTISA_W - 1];
endfunction

function IsQuietNaN();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0) && GetMantissa()[MANTISA_W - 1];
endfunction

function IsInfinity();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0);
endfunction

function IsPositiveInfinity();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0) && (GetSign() == 0);
endfunction

function IsNegativeInfinity();
    return (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0) && (GetSign() == 1);
endfunction

function IsSubnormal();
    return (GetExp() == 0) && (GetMantissa() != 0);
endfunction

function IsZero();
    return (GetExp() == 0) && (GetMantissa() == 0);
endfunction

endmodule
`endif
