`include "Defines.v"

module FP_IntToFP(clk, reset, done, value, out_value, rounding_mode_in, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
parameter [7 : 0] INTEGER_LENGTH = 32;
parameter SIGNED = 1;
localparam BIT_WIDTH = EXP_W + MANTISA_W + 1;
localparam signed [EXP_W : 0] E_BIAS = (2 ** (EXP_W - 1)) - 1;

input wire clk;
input wire reset = 0;
input wire [INTEGER_LENGTH - 1 : 0] value;
input wire [2 : 0] rounding_mode_in;
output reg done = 0;
output `FP_ARG out_value = 0;
output reg [4 : 0] flags = 0;

FP_rounding #(EXP_W, MANTISA_W) rnd
(
    .clk(clk),
    .enable(rnd_enabled),
    .value(inter_res), 
    .out_value(final_res),
    .rounding_mode(rounding_mode_in),
    .GRS(GRS),
    .done(rnd_done),
    .flags(flags)
);

typedef enum
{
    ConvertNumber,
    ShiftIntoMantissa,
    SetExp,
    Round,
    SetFlagsAndResult,
    Idle
} FP_IntToFP_state;

reg Sign = 0;
reg rnd_enabled = 0;
reg [INTEGER_LENGTH - 1 : 0] converted = 0;
reg [MANTISA_W : 0] mantissa = 0;
reg EXP_OF = 0;
// Keeps track of how many shifts were done until a bit is shifted into the mantissa
reg [7 : 0] ShiftsUntilMantissa = 0;
reg [EXP_W - 1 : 0] EXP_I = 0;
`FP_ARG inter_res = 0;
`FP_ARG final_res = 0;
FP_IntToFP_state state = Idle;

wire rnd_done;
wire[2 : 0] GRS;
assign GRS = converted[INTEGER_LENGTH - 1 : INTEGER_LENGTH - 3];

always @(posedge clk) begin
    if (reset) begin
        state <= ConvertNumber;
        done <= 0; // Just in case, probably unnecessary
    end else if(done)
        done <= 0;
    else
    case(state)
    ConvertNumber: begin
        if(SIGNED && value[INTEGER_LENGTH - 1]) begin
            converted <= (~value) + 1;
            Sign <= 1;
        end else
            converted <= value;
        state <= ShiftIntoMantissa;
    end
    ShiftIntoMantissa: begin
        if(mantissa[MANTISA_W] || {mantissa, converted} == 0) begin  // Is the implicit bit set?
            state <= SetExp;
            {EXP_OF, EXP_I} <= INTEGER_LENGTH - (ShiftsUntilMantissa - 1'b1) + E_BIAS - 1;
        end
        else begin
            {mantissa, converted} <= {mantissa, converted} << 1;
            if(|mantissa == 0)
                ShiftsUntilMantissa <= ShiftsUntilMantissa + 1;
        end
    end
    SetExp: begin
        inter_res <= {Sign, EXP_I, mantissa[MANTISA_W - 1 : 0]};
        flags[`FP_FLG_OF] <= EXP_OF;
        // TODO: proper overflow
        state <= Round;
    end
    Round: begin
        if(rnd_done) begin
            rnd_enabled <= 0;
            state <= SetFlagsAndResult;
        end else
            rnd_enabled <= 1;
    end
    SetFlagsAndResult: begin
        done <= 1;
        state <= Idle;
        out_value <= final_res;
    end
    Idle: begin /* Do nothing */ end
    endcase
end
endmodule
