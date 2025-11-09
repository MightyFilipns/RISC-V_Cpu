`include "Defines.v"
// `include "FP_Class.v"
`ifndef FP_ROUNDING_GUARD
`define FP_ROUNDING_GUARD
module FP_rounding(clk, enable, value, out_value, rounding_mode, GRS, done, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
parameter BIT_WIDTH = 32;
localparam MAX_FINITE_EXP = (2 ** EXP_W) - 2;
input reg clk;
input reg enable;
input reg[2 : 0] rounding_mode, GRS;
input `FP_ARG value;
output reg done = 0;
output `FP_ARG out_value;
output reg [4 : 0] flags;

reg [MANTISA_W + 1 : 0] mantissa = 0;
reg [EXP_W - 1 : 0] exp = 0;

wire [MANTISA_W + 1 : 0] shifted_m = mantissa >> 1;

FP_Class #(EXP_W, MANTISA_W) vCls (value);

wire vsign;
wire[MANTISA_W - 1 : 0] final_mantissa;

assign vsign = vCls.GetSign();
assign final_mantissa = mantissa[MANTISA_W - 1 : 0];



typedef enum bit[1 : 0]
{
    SetVars,
    Round,
    CheckOverflow
} rounding_mode_state_e;

rounding_mode_state_e state = SetVars;

always @(posedge clk) begin
if(enable) begin
    unique case (state)
    SetVars: begin
        // NaN and Infinites can't be rounded in any way
        // If GRS is zero no rounding can happen
        if(done) begin
            done <= 0;
        end
        else if(vCls.IsNaN() || vCls.IsInfinity() || GRS == 0) begin
            done <= 1;
            out_value <= value;
            flags[`FP_FLG_NX] <= GRS != 0;
        end else begin
            mantissa[MANTISA_W - 1 : 0] <= vCls.GetMantissa();
            mantissa[MANTISA_W] <= ~vCls.IsSubnormal() && !vCls.IsZero();
            exp <= vCls.GetExp();
            state <= Round;
            done <= 0;
            flags[`FP_FLG_NX] <= GRS != 0;
        end
    end
    Round: begin
    unique case (rounding_mode)
        `RM_TO_NEAREST_EVEN: begin
            if(GRS > 4) begin
                mantissa <= mantissa + 1;
            end else if(GRS == 4) begin
                if(mantissa[MANTISA_W])
                    mantissa <= mantissa + 1;
            end
        end
        `RM_TOWARDS_ZERO: begin
            // Do nothing
        end
        `RM_ROUND_UP: begin
            if(GRS != 0 && !vsign) begin
                mantissa <= mantissa + 1;
            end
        end
        `RM_ROUND_DOWN: begin
            if(GRS != 0 && vsign)
                mantissa <= mantissa + 1;
        end
        `RM_TO_NEAREST_MAX_MAG: begin
            // TODO: implement
        end
        default: $display("Rounding mode not implemented %d", rounding_mode);
    endcase
    state <= CheckOverflow;
    end
    CheckOverflow: begin
        if(mantissa[MANTISA_W + 1]) // Has carry?
        begin
            if(exp == MAX_FINITE_EXP) begin begin
                out_value <= HandleOverFlow(rounding_mode, vsign);
                flags[`FP_FLG_OF] <= 1;
            end
            end else if(exp >= 1)
                out_value <= {vsign, exp + 1'b1, shifted_m[MANTISA_W - 1 : 0]};
            else // exp == 0
                out_value <= {vsign, {{EXP_W - 1{1'b0}}, 1'b1}, final_mantissa};
        end
        else begin
            out_value <= {vsign, exp, final_mantissa};
        end
        state <= SetVars;
        done <= 1;
    end
    endcase
end else
    done <= 0;
end

function `FP_ARG HandleOverFlow(input reg[2 : 0] a_round_mode, reg sign);
unique case (a_round_mode)
    `RM_TO_NEAREST_EVEN: begin
       return GetInfinity(sign);
    end
    `RM_TOWARDS_ZERO: begin
        return GetLargestFiniteNumber(sign);
    end
    `RM_ROUND_UP: begin
        if(!sign)
            return GetInfinity(0);
        else
            return GetLargestFiniteNumber(1);
    end
    `RM_ROUND_DOWN: begin
        if(sign)
            return GetInfinity(1);
        else
            return GetLargestFiniteNumber(0);
    end
    `RM_TO_NEAREST_MAX_MAG: begin
        return 0; // FIX
    end
    default: $display("Rounding mode not implemented %d in overflow handling", rounding_mode);
endcase
endfunction

function `FP_ARG GetInfinity(input reg sign);
    return { sign, {EXP_W{1'b1}}, {(MANTISA_W){1'b0}} };
endfunction

function `FP_ARG GetLargestFiniteNumber(input reg sign);
    return { sign, {(EXP_W - 1){1'b1}}, 1'b0, {(MANTISA_W){1'b1}} };
endfunction

endmodule

`endif
