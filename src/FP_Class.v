`ifndef FP_CLASS_GUARD
`define FP_CLASS_GUARD
`include "Defines.v"
module FP_Class(value);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
input `FP_ARG value;

`FP_ARG retv = 0;

wire [MANTISA_W - 1 : 0] internal_mantissa = value[MANTISA_W - 1 : 0];
wire [EXP_W - 1 : 0] internal_exp = value[MANTISA_W + EXP_W - 1 : MANTISA_W];


reg retb = 0;

reg [MANTISA_W - 1 : 0] ret2 = 0;

function automatic `FP_ARG GetInfinity(input reg sign);
    retv = {sign, {EXP_W{1'b1}}, {(MANTISA_W){1'b0}} };
    GetInfinity = retv;
endfunction

function `FP_ARG GetLargestFiniteNumber(input reg sign);
    retv =  { sign, {(EXP_W - 1){1'b1}}, 1'b0, {(MANTISA_W){1'b1}} };
    GetLargestFiniteNumber = retv;
endfunction

function `FP_ARG GetSNAN();
    retv =  { 1'b0, {EXP_W{1'b1}},  2'b01, {(MANTISA_W - 2){1'b0}}};
    GetSNAN = retv;
endfunction

function `FP_ARG GetQNAN();
    retv =  { 1'b0, {EXP_W{1'b1}}, 2'b10, {(MANTISA_W - 2){1'b0}}};
    GetQNAN = retv;
endfunction

function `FP_ARG AbsoluteValue();
    retv =  value & {1'b0, {BIT_WIDTH-1{1'b1}}}; // Set the sign to zero
    AbsoluteValue = retv;
endfunction

function automatic GetSign();
    retb =  value[BIT_WIDTH - 1];
    GetSign = retb;
endfunction

function automatic [EXP_W - 1 : 0] GetExp();
    retv =  value[MANTISA_W + EXP_W - 1 : MANTISA_W];
    GetExp = retv;
endfunction

function automatic [MANTISA_W - 1 : 0] GetMantissa();
    ret2 =  value[MANTISA_W - 1 : 0];
    GetMantissa = ret2;
endfunction

function automatic IsNaN();
    retb =  (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0);
    IsNaN = retb;
endfunction

function automatic IsSignalingNaN();
    retb =  (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0) && internal_mantissa[MANTISA_W - 1];
    IsSignalingNaN = retb;
endfunction

function automatic IsQuietNaN();
    retb =  (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() != 0) && internal_mantissa[MANTISA_W - 1];
    IsQuietNaN = retb;
endfunction

function automatic IsInfinity();
    retb =  (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0);
    IsInfinity = retb;
endfunction

function automatic IsPositiveInfinity();
    retb =  (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0) && (GetSign() == 0);
    IsPositiveInfinity = retb;
endfunction

function automatic IsNegativeInfinity();
    retb =  (GetExp() == (2 ** EXP_W) - 1) && (GetMantissa() == 0) && (GetSign() == 1);
    IsNegativeInfinity = retb;
endfunction

function automatic IsSubnormal();
    retb =  (GetExp() == 0) && (GetMantissa() != 0);
    IsSubnormal = retb;
endfunction

function automatic IsZero();
    retb =  (GetExp() == 0) && (GetMantissa() == 0);
    IsZero = retb;
endfunction

function automatic IsFiniteNumberNonZero();
    retb =  !IsInfinity() && !IsNaN() && !IsZero();
    IsFiniteNumberNonZero = retb;
endfunction

function automatic IsFiniteNumber();
    retb =  !IsInfinity() && !IsNaN();
    IsFiniteNumber = retb;
endfunction

function `FP_ARG HandleOverFlow(input reg [2:0] a_round_mode, reg sign);
unique case (a_round_mode)
    `RM_TO_NEAREST_EVEN: begin
       HandleOverFlow = GetInfinity(sign);
    end
    `RM_TOWARDS_ZERO: begin
        HandleOverFlow =  GetLargestFiniteNumber(sign);
    end
    `RM_ROUND_UP: begin
        if(!sign)
            HandleOverFlow = GetInfinity(0);
        else
            HandleOverFlow = GetLargestFiniteNumber(1);
    end
    `RM_ROUND_DOWN: begin
        if(sign)
            HandleOverFlow = GetInfinity(1);
        else
            HandleOverFlow = GetLargestFiniteNumber(0);
    end
    `RM_TO_NEAREST_MAX_MAG: begin
        HandleOverFlow =  0; // FIX
    end
    default: $display("Rounding mode not implemented %d", a_round_mode);
endcase
endfunction

endmodule
`endif
