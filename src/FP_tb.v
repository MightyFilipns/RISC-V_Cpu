// `include "FP_Comparer"

typedef enum
{
    Addition,
    Subtraction,
    Multiplication,
    Divison,
    Squareroot,
    FusedMultiplyAdd
} e_fp_op;

module FP_tb
(
    input wire a_Clock,
    input reg [31:0] a_TestVal,
    input reg [31:0] a_TestVal2,
    input reg [2:0] a_Rounding,
    input e_fp_op a_Operation,
    output reg[31:0] a_OutVal,
    output reg[4:0] a_Flags
);

FP_Comparer f();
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

    f.SetRounding(a_Rounding);
    a_Flags = 0;
    unique case(a_Operation)
        Addition: a_OutVal = f.AddFP(a_TestVal, a_TestVal2);
        Subtraction: a_OutVal = f.SubFP(a_TestVal, a_TestVal2);
        Multiplication: a_OutVal = f.MultiplyFP(a_TestVal, a_TestVal2);
        Divison: a_OutVal = f.DivideFP(a_TestVal, a_TestVal2);
    endcase

    // $display("%0X - %0X - Sum: %0X", a_TestVal, a_TestVal2, a_OutVal);
    // $finish();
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
    FP_tb.a_Flags[2] = val;
end
endfunction
