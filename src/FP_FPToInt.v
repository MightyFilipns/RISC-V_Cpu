`include "Defines.v"

module FP_FPToInt(clk, reset, done, value, out_value, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
parameter [7 : 0] INTEGER_LENGTH = 32;
parameter SIGNED = 1;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
localparam signed [EXP_W : 0] E_BIAS = (2 ** (EXP_W - 1)) - 1;

input wire clk;
input wire reset = 0;
input wire [INTEGER_LENGTH - 1 : 0] value;
output reg done = 0;
output `FP_ARG out_value = 0;
output reg [4 : 0] flags = 0;

typedef enum
{
    Idle,
    SpecialCaseCheck
} FPToInt_State;

FPToInt_State calc_state = Idle;

FP_Class #(EXP_W, MANTISA_W) vCls(value);

always @(posedge clk) begin
    if(reset) begin
        calc_state <= SpecialCaseCheck;
    end
    case(calc_state)
    SpecialCaseCheck: begin
        if(vCls.GetExp() < E_BIAS) begin
            out_value <= 0;
            done <= 0;
            // TODO: depending on rounding sometimes 1 may need to be returned
        end
    end
    endcase
end
endmodule
