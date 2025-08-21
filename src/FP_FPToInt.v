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

reg [INTEGER_LENGTH + MANTISA_W : 0] inter_res = 0;

typedef enum
{
    Idle,
    SpecialCaseCheck,
    ShiftMantissa,
    ConvertSigned
} FPToInt_State;

wire [MANTISA_W - 1 : 0] mantissa_part; 
wire [INTEGER_LENGTH - 1: 0] int_part;

assign mantissa_part = inter_res[MANTISA_W - 1 : 0];
assign int_part = inter_res[MANTISA_W - 1 + INTEGER_LENGTH : MANTISA_W];

FPToInt_State calc_state = Idle;

FP_Class #(EXP_W, MANTISA_W) vCls(value);

always @(posedge clk) begin
    if(reset) begin
        calc_state <= SpecialCaseCheck;
        done <= 0;
    end else if (done)
        done <= 0;
    else
    case(calc_state)
    SpecialCaseCheck: begin
        if(vCls.GetExp() < $unsigned(E_BIAS[EXP_W - 1 : 0])) begin
            out_value = 0;
            done <= 1;
            // TODO: depending on rounding sometimes 1 may need to be returned
        end if(vCls.GetExp() >= $unsigned(E_BIAS[EXP_W - 1 : 0] + INTEGER_LENGTH - (SIGNED ? {{EXP_W - 1{1'b0}}, 1'b1} : {EXP_W{1'b0}}))) begin
            out_value = 0;
            done <= 1;
            // TODO: handle overflow properly
        end
        else if(vCls.IsZero()) begin
            out_value = 0;
            done <= 1;
        end 
        else if(vCls.GetSign() && !SIGNED) begin
            out_value = 0;
            done <= 1;
        end
        else begin
            inter_res[MANTISA_W] <= ~vCls.IsSubnormal() && !vCls.IsZero();
            inter_res[MANTISA_W - 1 : 0] <= vCls.GetMantissa();
            calc_state <= ShiftMantissa;
        end
    end
    ShiftMantissa: begin
        inter_res <= inter_res << (vCls.GetExp() - E_BIAS);
        calc_state <= ConvertSigned;
        // TODO: in case if MANTISS_W + 1 > INTEGER_LENGTH. rounding may need to be done
    end
    ConvertSigned: begin
        if(SIGNED && vCls.GetSign())
            inter_res <= (~inter_res) + 1;
        calc_state <= Idle;
        done <= 1;
        out_value = inter_res[INTEGER_LENGTH + MANTISA_W - 1 : MANTISA_W];
    end
    endcase
end
endmodule
