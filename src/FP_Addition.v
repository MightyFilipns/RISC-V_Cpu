`include "Defines.v"
module FP_Addition(clk, v1, v2, out, rounding_mode, reset, done);
parameter BIT_WIDTH = 32;
parameter EXP_W = 8;
parameter MANTISA_W = 23;

input `FP_ARG_WIRE v1, v2;
input wire `FP_ROUNDING_MODE_SIZE rounding_mode;
input wire reset;
output `FP_ARG out;
output reg done;
input wire clk;

typedef enum
{
    Idle,
    CheckSpecialCase
} FP_Addition_state;

FP_Addition_state calc_state = Idle;
always @(posedge clk) begin
    if(reset) begin
        calc_state <= CheckSpecialCase;
        done <= 0;
    end else if(done)
        done <= 0;
    else
    case(calc_state)
    Idle: begin end
    CheckSpecialCase: begin
        // TODO: to things
    end
    endcase
end

endmodule
