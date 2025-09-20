`include "Defines.v"
module FP_Division(clk, v1, v2, out, rounding_mode, reset, done, flags);
parameter EXP_W = 8;
parameter MANTISA_W = 23;
localparam BIT_WIDTH = MANTISA_W + EXP_W + 1;
localparam [EXP_W : 0] E_BIAS = ((2 ** (EXP_W - 1)) - 1);
localparam [EXP_W : 0] MAX_FINITE_EXP = ((2 ** EXP_W) - 2);

input `FP_ARG_WIRE v1, v2;
input wire `FP_ROUNDING_MODE_SIZE rounding_mode;
input wire reset;
output `FP_ARG out;
output reg done;
output reg [4 : 0] flags;
input wire clk;

wire out_sign;
reg [EXP_W + 1 : 0] exp_intermediate = 0, ei2 = 0, ec1 = 0, ec2 = 0;
reg [(3 * MANTISA_W) + 1 + 3 : 0] em1, em2, em3;
reg S = 0;
wire [2 : 0] GRS = em3[2 + MANTISA_W : MANTISA_W];
integer i = 0;
reg [EXP_W : 0] shift_counter = 0;

// assign GRS = em3[2 + MANTISA_W : MANTISA_W];
assign out_sign = fv1.GetSign() ^ fv2.GetSign();


typedef enum 
{
    Idle,
    CheckSpecialCase,
    CalcExpInter,
    SetupMantissas,
    FixSubNormals,
    CheckUnderflow,
    DivMantissas,
    CalcStickyBit,
    ShiftMantissa,
    HandleImplicitBit,
    CheckOverflow, 
    SetStickyBit,
    DoRounding,
    SetResult
} DivState;

DivState calc_state = Idle;

FP_Class #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W)) fv1(v1);
FP_Class #(.EXP_W(EXP_W), .MANTISA_W(MANTISA_W)) fv2(v2);

`define EXIT_DIV \
        calc_state <= Idle; \
        done <= 1;

`define IMPLICIT_BIT_DIV (2 * MANTISA_W) + 3
`define EM_F_DIVIDE_INC em3[MANTISA_W + 3 + MANTISA_W : 3 + MANTISA_W] <= em3[MANTISA_W + 3 + MANTISA_W : 3 + MANTISA_W] + 1;

// TODO: handle subnormals properly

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
        if(fv1.IsSignalingNaN() || fv2.IsSignalingNaN() && ~(fv1.IsQuietNaN() || fv1.IsQuietNaN()))
            flags[`FP_FLG_NV] <= 1;

        if(fv1.IsNaN() || fv2.IsNaN()) begin
            out <= fv1.GetQNAN();
            `EXIT_DIV
        end else if (fv2.IsZero()) begin
            if(fv1.IsZero()) begin
                flags[`FP_FLG_NV] <= 1;
                out <= fv1.GetQNAN();
                `EXIT_DIV
            end else if(fv1.IsFiniteNumberNonZero()) begin
                flags[`FP_FLG_DZ] <= 1;
                out <= fv1.GetInfinity(out_sign);
                `EXIT_DIV
            end else begin
                out <= fv1.GetInfinity(out_sign);
                `EXIT_DIV
            end
        end
        else if(fv1.IsInfinity() && fv2.IsInfinity()) begin
            flags[`FP_FLG_NV] <= 1;
            out <= fv1.GetQNAN();
            `EXIT_DIV
        end 
        else if(fv1.IsFiniteNumber() && fv2.IsInfinity()) begin
            out <= 0;
            `EXIT_DIV
        end
        else if(fv2.IsFiniteNumber() && fv1.IsInfinity()) begin
            out <= fv1.GetInfinity(out_sign);
            `EXIT_DIV
        end else if(fv1.IsZero()) begin
            out <= 0;
            `EXIT_DIV
        end else begin
            ei2 <= 0;
            ec1 <= fv1.IsSubnormal() ? { 1'b0, {EXP_W{1'b0}}, 1'b1} : { 2'b00, fv1.GetExp() };
            ec2 <= fv2.IsSubnormal() ? { 1'b0, {EXP_W{1'b0}}, 1'b1} : { 2'b00, fv2.GetExp() };
            shift_counter <= 0;
            calc_state <= CalcExpInter;
        end
    end
    CalcExpInter: begin
        exp_intermediate <= ($signed(ec1) - $signed(ec2)) + E_BIAS;
        em1 <= 0;
        em2 <= 0;
        em3 <= 0;
        calc_state <= SetupMantissas;
    end
    SetupMantissas: begin
        em1[3 * MANTISA_W + 3] <= ~fv1.IsSubnormal() && !fv1.IsZero();
        em2[MANTISA_W] <= ~fv2.IsSubnormal() && !fv2.IsZero();
        em1[3 * MANTISA_W - 1 + 3 : (2 * MANTISA_W) + 3] <= fv1.GetMantissa();
        em2[MANTISA_W - 1 : 0] <= fv2.GetMantissa();
        calc_state <= FixSubNormals;
    end
    FixSubNormals: begin
        if(!em2[MANTISA_W] && !em1[3 * MANTISA_W + 3]) begin
            em1 <= em1 << 1;
            em2 <= em2 << 1;
        end else if(!em1[3 * MANTISA_W + 3]) begin
            exp_intermediate <= exp_intermediate - 1;
            em1 <= em1 << 1;
        end else if(!em2[MANTISA_W]) begin
            exp_intermediate <= exp_intermediate + 1;
            em2 <= em2 << 1;
        end else 
            calc_state <= CheckUnderflow;
    end
    CheckUnderflow: begin
        $display("preEI: %d %d", $signed(exp_intermediate), $unsigned(exp_intermediate));
        if(ec1 < ec2 && $signed(exp_intermediate) <= -MANTISA_W) begin
            flags[`FP_FLG_UF] <= 1;
            flags[`FP_FLG_NX] <= 1;
            out <= 0;
            `EXIT_DIV
        end else if($signed(exp_intermediate) <= 0) begin
            ei2 <= (~exp_intermediate) + 2;
            exp_intermediate <= 0;
            if(ei2 >= MANTISA_W + 3)
                ei2 <= MANTISA_W + 3;
            
            calc_state <= DivMantissas;
        end else begin
            $display("EI: %d", exp_intermediate);
            calc_state <= DivMantissas;
        end
    end
    DivMantissas: begin
        em3 <= em1 / em2;
        S <= ((em1 % em2) != 0);

        i <= 3;
        calc_state <= CalcStickyBit;
    end
    CalcStickyBit: begin
        //S = |em3[MANTISA_W - 2 : 0];
        if(i < ei2 && !S) begin
            S <= S | em3[i + MANTISA_W];
            i <= i + 1;
        end else 
            calc_state <= ShiftMantissa;
    end
    ShiftMantissa: begin
        em3 <= em3 >> ei2;
        i <= 0;
        calc_state <= HandleImplicitBit;
    end
    HandleImplicitBit: begin
        //S = |em3[MANTISA_W - 2 : 0];
        //em3[MANTISA_W - 2] = S;
        $display("em3: %b", em3);

        if(!em3[`IMPLICIT_BIT_DIV] && exp_intermediate[EXP_W - 1 : 0] > 0) begin
            if(exp_intermediate[EXP_W - 1 : 0] > 1)
                em3 <= em3 << 1;
            exp_intermediate[EXP_W - 1 : 0] <= exp_intermediate[EXP_W - 1 : 0] - 1;
            i <= i + 1;
        end else
            calc_state <= CheckOverflow;

        // $display("SHIFTING left cond: %b", !em_final[2 * MANTISA_W] && |em_final[MANTISA_W - 1 : 0]);
    end
    CheckOverflow: begin
        if(ec1 > ec2 && ($unsigned(exp_intermediate) > { 1'b0, $unsigned(MAX_FINITE_EXP)})) begin
            // $display("COND1: %b, COND2: %b",ec1 > ec2, ($unsigned(exp_intermediate) > $unsigned(E_BIAS)));
            flags[`FP_FLG_OF] <= 1;
            flags[`FP_FLG_NX] <= 1;
            out <= fv1.HandleOverFlow(rounding_mode, out_sign);
            `EXIT_DIV
        end else
            calc_state <= SetStickyBit;
    end
    SetStickyBit: begin
        em3[MANTISA_W] <= |em3[MANTISA_W - 1 : 0] | S;
        calc_state <= DoRounding;
    end
    DoRounding: begin
        // $display("em1: %b, em2: %b em3: %b GRS: %d ei2: %d", em1, em2, em3, GRS, ei2);
        $display("STICKY: %d - %d - %b", em3[MANTISA_W], GRS, em3[2 + MANTISA_W : MANTISA_W]);
        unique case (rounding_mode)
            `RM_TO_NEAREST_EVEN: begin
                if(GRS > 4) begin
                    `EM_F_DIVIDE_INC
                end else if(GRS == 4) begin
                    // $display("round check %b", em_final[MANTISA_W]);
                    if(em3[3 + MANTISA_W])
                        `EM_F_DIVIDE_INC
                end
            end
            `RM_TOWARDS_ZERO: begin
                // Do nothing
            end
            `RM_ROUND_UP: begin
                // $display("GRS: %d - OS: %d ", GRS, out_sign);
                if(GRS != 0 && !out_sign) begin
                    `EM_F_DIVIDE_INC
                end
            end
            `RM_ROUND_DOWN: begin
                if(GRS != 0 && out_sign)
                    `EM_F_DIVIDE_INC
            end
            `RM_TO_NEAREST_MAX_MAG: begin
                
            end
            default: $display("Division rounding mode not implemented %d", rounding_mode);
        endcase
        calc_state <= SetResult;
    end
    SetResult: begin
        flags[`FP_FLG_UF] <= (exp_intermediate[EXP_W - 1 : 0] == 0 && GRS != 0);
        flags[`FP_FLG_NX] <= (GRS != 0);

        out <= {out_sign, exp_intermediate[EXP_W - 1 : 0], em3[(2 * MANTISA_W) - 1 + 3 : 3 + MANTISA_W]};
        `EXIT_DIV
    end
    endcase
end

endmodule
