// `include "FP_Comparer"

typedef enum
{
    Addition,
    Subtraction,
    Multiplication,
    Divison,
    Squareroot,
    FusedMultiplyAdd,
    IntToFP,
    FPtoInt,
    FPtoIntUnSigned
} e_fp_op;

module FP_tb
(
    input wire a_Clock,
    input reg [31:0] a_TestVal,
    input reg [31:0] a_TestVal2,
    input reg [2:0] a_Rounding,
    input e_fp_op a_Operation,
    input wire a_FlagClear,
    input reg reset,
    output reg[31:0] a_OutVal,
    output reg[4:0] a_Flags,
    output reg a_done_signal
);

reg sqrt_enable = 0;
reg FP_TO_INTreset = 0;
reg FP_TO_INTreset_unsigned = 0;
FP_Comparer f();
// FP_SQRT fsq(
//     .clk(a_Clock),
//     .done(a_done_signal),
//     .value(a_TestVal),
//     .result(a_OutVal),
//     .enabled(sqrt_enable),
//     .flags(a_Flags),
//     .rounding_mode(a_Rounding)
// );

// FP_IntToFP itofp(
//     .clk(a_Clock),
//     .reset(int_to_fp_reset),
//     .done(a_done_signal),
//     .value(a_TestVal),
//     .out_value(a_OutVal),
//     .rounding_mode_in(a_Rounding),
//     .flags(a_Flags)
// );

FP_FPToInt fptoi(
    .clk(a_Clock),
    .rounding_mode_in(a_Rounding),
    .reset(FP_TO_INTreset),
    .done(a_done_signal),
    .value(a_TestVal),
    .out_value(a_OutVal),
    .flags(a_Flags)
);

FP_FPToInt #(.MANTISA_W(23), .EXP_W(8), .SIGNED(0))
fptoi_unsigned
(
    .clk(a_Clock),
    .rounding_mode_in(a_Rounding),
    .reset(FP_TO_INTreset_unsigned),
    .done(a_done_signal),
    .value(a_TestVal),
    .out_value(a_OutVal),
    .flags(a_Flags)
);

reg int_to_fp_reset = 0;
// initial begin
//     $dumpfile("dump.vcd");
//     $dumpvars (0);
// end

always @(posedge a_Clock) begin
    /*
    $display("Num: %b", a_TestVal);
    $display("Exp: %d - %d", f.GetExp(a_TestVal), f.GetMantissa(a_TestVal));
    $display("Is nan - %0X", f.IsNaN(a_TestVal));
    $display("Is inf - %0X", f.IsInfinity(a_TestVal));
    $display("Is pos inf - %0X", f.IsPositiveInfinity(a_TestVal));
    $display("Is neg inf - %0X", f.IsNegativeInfinity(a_TestVal));
    $display("Is subnormal - %0X", f.IsSubnormal(a_TestVal));
    $display("Is zero - %0X", f.IsZero(a_TestVal));

    $display("Comparing %0X", f.ComapreVals(a_TestVal, a_TestVal2));

    $display("Greater than %0X", f.GreaterThan(a_TestVal, a_TestVal2));
    */

    // f.SetRounding(a_Rounding);
    // a_Flags = 0;
    // sqrt_enable = 0;
    // $display("FPINT2 %d", reset);
    unique case(a_Operation)
        // Addition: begin a_OutVal = f.AddFP(a_TestVal, a_TestVal2); a_done_signal <= 1; end
        // Subtraction: begin a_OutVal = f.SubFP(a_TestVal, a_TestVal2); a_done_signal <= 1; end
        // Multiplication: begin a_OutVal = f.MultiplyFP(a_TestVal, a_TestVal2); a_done_signal <= 1; end
        // Divison: begin a_OutVal = f.DivideFP(a_TestVal, a_TestVal2); a_done_signal <= 1; end
        // Squareroot: sqrt_enable = 1;
        IntToFP: begin
            $display("FPINT %d", reset);
            int_to_fp_reset <= reset;
        end
        FPtoInt: begin
            FP_TO_INTreset <= reset;
        end
        FPtoIntUnSigned: begin
            FP_TO_INTreset_unsigned <= reset;
        end
    endcase

    // $display("%0X - %0X - Sum: %0X", a_TestVal, a_TestVal2, a_OutVal);
    // $finish();
   //  $display("Flags TB: %d\n", a_Flags);
end


always @(posedge a_FlagClear) begin
    a_Flags = 0;
end

endmodule

function void SetNX(reg val);
begin
    FP_tb.a_Flags[0] |= val;
end
endfunction

function void SetUF(reg val);
begin
    FP_tb.a_Flags[1] |= val;
end
endfunction

function void SetDZ(reg val);
begin
    FP_tb.a_Flags[3] |= val;
end
endfunction

function void SetNV(reg val);
begin
    FP_tb.a_Flags[4] |= val;
end
endfunction
function void SetOF(reg val);
begin
    FP_tb.a_Flags[2] |= val;
end
endfunction
