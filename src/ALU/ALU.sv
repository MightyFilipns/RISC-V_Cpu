// ALU hardcoded to 64bits

// TODO: add 32bit mode
module CPU_ALU(clk, val1, val2, val1_signed, val2_signed, outval, operation, done, reset, return_32bit, return_high_bits);
`include "Defines.v"

input wire clk;
input wire [63:0] val1;
input wire [63:0] val2;
input wire val1_signed;
input wire val2_signed;
input wire[3 : 0] operation;
input wire return_high_bits;
input wire reset;
input wire return_32bit;
output reg[`REGLEN : 0] outval;
output reg done;

// redo
reg is_result_negative;

wire is_signed_res = val1_signed | val2_signed;
wire [63:0] mask32bit = return_32bit ? 64'h0000_0000_FFFF_FFFF : 64'hFFFF_FFFF_FFFF_FFFF;

reg[63:0] unsigned_val1 = 0;
reg[63:0] unsigned_val2 = 0;

reg[127:0] unsigned_result = 0;

reg special_case; // Should the value be converted in Finalize stage

typedef enum bit[3 : 0]
{
    OpMul,
    OpDiv,
    OpMod,
    OpShiftRight,
    OpShiftRightArthimetic,
    OpShiftLeft,
    OpAdd,
    OpSub,
    OpSetLessThan,
    OpSetLessThanUnsigned,
    OpAnd,
    OpOr,
    OpXor
} alu_op_mode_e;

wire[63:0] bits_to_return = return_high_bits ? unsigned_result[127:64] : unsigned_result[63:0];

typedef enum bit[1 : 0]
{
    Idle,
    Init,
    Calculate,
    Finalize
} alu_calc_state_e;

alu_calc_state_e state = Idle;

reg cond1 = 0;
reg cond2 = 0;

reg [63:0] alt_val1 = 0;
reg [63:0] alt_val2 = 0;

reg [63:0] sh_inp1 = 0;//return_32bit ? {{32{1'b0}}, unsigned_val1[31:0]} : unsigned_val1;
reg [5:0] sh_amt = 0;//return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];

always @(posedge clk) begin
    if(done)
        done <= 0;
    if(reset) begin
        state <= Init;
        cond1 <= (val1_signed && val1[63]);
        cond2 <= (val2_signed && val2[63]);
        alt_val1 <= ~val1 + 1;
        alt_val2 <= ~val2 + 1;
    end
    unique case(state)
    Idle: begin /* Do nothing */ end
    Init: begin
        unsigned_val1[63:0] <= (cond1 ? alt_val1 : val1) & mask32bit;
        unsigned_val2[63:0] <= (cond2 ? alt_val2 : val2) & mask32bit;
        special_case <= 0;
        state <= Calculate;
    end
    Calculate: begin
        if(is_signed_res) begin
            DetermineSign();
        end else begin
            is_result_negative <= 0;
        end
        unique case(operation)
            OpMul:                  MUL();
            OpDiv:                  DIV_MOD(0);
            OpMod:                  DIV_MOD(1);
            OpShiftRight,
            OpShiftLeft,
            OpShiftRightArthimetic: LogicShifter(operation == OpShiftLeft, operation == OpShiftRightArthimetic);
            OpAdd:                  unsigned_result[64:0]  <= ADD();
            OpSub:                  unsigned_result[64:0]  <= SUB();
            OpSetLessThan:          unsigned_result[63:0]  <= SLT();
            OpSetLessThanUnsigned:  unsigned_result[63:0]  <= SLTU();
            OpAnd:                  unsigned_result[63:0]  <= AND();
            OpOr:                   unsigned_result[63:0]  <= OR();
            OpXor:                  unsigned_result[63:0]  <= XOR();
            default: begin end
        endcase
        if(operation != OpMul && operation != OpDiv && operation != OpMod && operation != OpShiftRight && operation != OpShiftLeft && operation != OpShiftRightArthimetic) begin
              state <= Finalize;  
        end
    end
    Finalize: begin
        if(is_signed_res) begin
            outval <= is_result_negative && !special_case ? ~bits_to_return + 1 : bits_to_return;
        end else
            outval <= bits_to_return;
        done <= 1;
        state <= Idle;
    end
    endcase
end

typedef enum bit[2 : 0]
{
    Idle_shifter,
    St0,
    St1,
    St2,
    St3
} shifter_state_e;

shifter_state_e sh_state = St0;


reg[63:0] pre;
reg[63:0] res;
reg fill_bit = 0;
task automatic LogicShifter(input is_left, input arth);
    logic[63:0] res2;
    logic [63:0] s0, s1, s2, s3, s4;
    
    case(sh_state)
        Idle_shifter: begin end
        St0: begin
            sh_inp1 <= return_32bit ? {arth ? {32{unsigned_val1[31]}} : 32'b0, unsigned_val1[31:0]} : unsigned_val1;
            sh_amt <= return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];
            sh_state <= St1;
            if(arth) begin
                fill_bit <= return_32bit ? unsigned_val1[31] : unsigned_val1[63];
            end else begin
                fill_bit <= 0;
            end

        end
        St1: begin
            for (integer i = 0; i < 64; i = i + 1) begin
                pre[i] <= is_left ? sh_inp1[64-1-i] : sh_inp1[i];
            end
            sh_state <= St2;
        end
        St2: begin
            s0 = sh_amt[0] ? {{1{fill_bit}},        pre[63:1]} : pre;
            s1 = sh_amt[1] ? {{2{fill_bit}},         s0[63:2]} : s0;
            s2 = sh_amt[2] ? {{4{fill_bit}},         s1[63:4]} : s1;
            s3 = sh_amt[3] ? {{8{fill_bit}},         s2[63:8]} : s2;
            s4 = sh_amt[4] ? {{16{fill_bit}},        s3[63:16]} : s3;
            res <= sh_amt[5] ? {{32{fill_bit}},       s4[63:32]} : s4;
            sh_state <= St3;
        end
        St3: begin
            for (integer i = 0; i < 64; i = i + 1)
                res2[i] = is_left ? res[64-1-i] : res[i];
            
            unsigned_result[63:0] <= return_32bit ? {{32{res2[31]}}, res2[31:0]} : res2;
            sh_state <= St0;
            state <= Finalize;
        end
        default: begin end
    endcase
endtask

typedef enum bit[1 : 0]
{
    Idle_mult,
    mul_St1,
    mul_St2
} mult_state_e;

mult_state_e mul_state = mul_St1;

reg [127:0] mult_temp;
task automatic MUL();
    case(mul_state)
        Idle_mult: begin end
        mul_St1: begin
            mult_temp <= $unsigned(unsigned_val1) * $unsigned(unsigned_val2);
            mul_state <= mul_St2;
        end
        mul_St2: begin
            if(val1_signed && !val2_signed && val1[63]) begin
                unsigned_result <= ~mult_temp + 1;
            end else begin
                unsigned_result <= mult_temp;
            end
            mul_state <= mul_St1;
            state <= Finalize;
        end
        default: begin end
    endcase
endtask
/*
// TODO: properly check for signed overflow
function automatic [63:0] MOD();
    if(unsigned_val2[63:0] == 0)
        return unsigned_val1[63:0];
    else if(unsigned_val1[63] == 1 && unsigned_val1[62:0] == 0 && &unsigned_val2[63:0] == 1 && val1_signed)
        return 0;
    else
        return 0; //$unsigned(unsigned_val1[63:0]) % $unsigned(unsigned_val2[63:0]);
endfunction
*/
typedef enum bit[2 : 0]
{
    Idle_div,
    div_St0,
    div_check,
    div_St1,
    div_St2,
    div_St3,
    div_St4
} div_state_e;

div_state_e div_state = div_St1;

reg [6:0] div_index = 0;
reg signed [127:0] remainder_temp;
reg [127:0] quotient_temp;
reg [127:0] denominator_reg;

reg[63:0] quotient;
reg[63:0] remainder;

reg [63:0] lval1;
reg [63:0] lval2;

reg flag1;
reg flag2;
reg flag3;
reg flag4;

task automatic DIV_MOD(input do_mod);

    // reg [63:0] res;
    reg do_div = 0;
    case(div_state)
        Idle_div: begin end
        div_St0: begin
            lval1 <= return_32bit ? {{32{1'b0}}, unsigned_val1[31:0]} : unsigned_val1;
            lval2 <= return_32bit ? {{32{1'b0}}, unsigned_val2[31:0]} : unsigned_val2;
            div_state <= div_check;
        end
        div_check: begin
            flag1 <= lval2[63:0] == 0;
            flag2 <= lval1[63] == 1 && lval1[62:0] == 0 && &lval2[63:0] == 1 && val1_signed && do_mod;
            flag3 <= SignedOverFlow(lval1, lval2) && !do_mod;
            flag4 <= lval2 > lval1;
            div_state <= div_St1;
        end
        div_St1: begin
            if(flag1) begin
                if(do_mod) begin
                    unsigned_result[63:0] <= val1;
                end else begin
                    unsigned_result[63:0] <= return_32bit ? 64'h00_00_00_00_FF_FF_FF_FF : 64'hFF_FF_FF_FF_FF_FF_FF_FF;
                end
                do_div = 1;
                special_case <= 1;
                state <= Finalize;
                div_state <= div_St0;
            end
            if(flag2) begin
                unsigned_result[63:0] <= 0;
                special_case <= 1;
                do_div = 1;
                state <= Finalize;
                div_state <= div_St0;
            end
            if (flag3) begin
                unsigned_result[63:0] <= return_32bit ? {{32{1'b0}}, 1'b1, {31{1'b0}}} : {1'b1, {63{1'b0}}};
                special_case <= 1;
                do_div = 1;
                state <= Finalize;
                div_state <= div_St0;
            end
            if(flag4) begin
                if (do_mod) begin
                    unsigned_result[63:0] <= return_32bit ? {{32{lval1[31]}}, lval1[31:0]} : lval1;
                end else begin
                    unsigned_result[63:0] <= 0;
                end
                special_case <= 1;
                do_div = 1;
                state <= Finalize;
                div_state <= div_St0;
            end
            if(!do_div) begin
                div_state <= div_St2;
                quotient_temp <= 0;
                div_index <= 63;
                remainder_temp <= { {64{1'b0}}, unsigned_val1};
                denominator_reg <=  {unsigned_val2, {64{1'b0}}};
            end
        end
        div_St2: begin
            if (div_index == 0)
                div_state <= div_St3;
        
            if (remainder_temp >= 0) begin
                quotient_temp[div_index] <= 1'b1;
                remainder_temp <= {remainder_temp[((64*2)-2):0], 1'b0} - denominator_reg;
                // $display("Index: %d, Data: %h, v1: %h, v2: %h", div_index, {{remainder_temp[((64*2)-2):0], 1'b0} - denominator_reg}, {remainder_temp[((64*2)-2):0], 1'b0}, denominator_reg);
            end
            else begin
                quotient_temp[div_index] <= 1'b0;
                remainder_temp <= {remainder_temp[((64*2)-2):0], 1'b0} + denominator_reg;
            end
            div_index <= div_index - 1;
        end
        div_St3: begin
            if (remainder_temp < 0) begin
                quotient <= {(quotient_temp - (~quotient_temp))-1}[63:0];
                remainder <= {(remainder_temp + denominator_reg) >>> 64}[63:0];
            end
            else begin
                quotient <= {(quotient_temp - (~quotient_temp))}[63:0];
                remainder <= {remainder_temp >> 64}[63:0];
            end
            div_state <= div_St4;
        end
        div_St4: begin
            unsigned_result[63:0] <= do_mod ? remainder : quotient;
            state <= Finalize;
            div_state <= div_St0;
        end
        default: begin end
    endcase
endtask

function automatic bit SignedOverFlow(input [63:0] in1, input [63:0] in2);
    if(val1_signed) begin
        if(return_32bit && $signed(in2[31:0]) == -1 && in1[31] == 1 && in1[30:0] == 0) begin
            return 1;
        end
        else if(!return_32bit && $signed(in2[63:0]) == -1 && in1[63] == 1 && in1[62:0] == 0) begin
            return 1;
        end else
            return 0;
    end
    return 0;
endfunction

function automatic [64:0] ADD();
    return return_32bit ? {{33{1'b0}}, val1[31:0] + val2[31:0]} : val1 + val2;
endfunction

function automatic [64:0] SUB();
    return return_32bit ? {{33{1'b0}}, val1[31:0] - val2[31:0]} : val1 - val2;
endfunction

function automatic [63:0] SLT();
    return {{63{1'b0}}, $signed(val1) < $signed(val2)};
endfunction

function automatic [63:0] SLTU();
    return {{63{1'b0}}, $unsigned(val1) < $unsigned(val2)};
endfunction

function automatic [63:0] AND();
    return val1 & val2;
endfunction

function automatic [63:0] OR();
    return val1 | val2;
endfunction

function automatic [63:0] XOR();
    return val1 ^ val2;
endfunction


// Assumes is_signed_res == 1
function void DetermineSign;
unique case(operation)
    OpMul: is_result_negative <= val1[63] ^ val2[63];
    OpDiv: is_result_negative <= val1[63] ^ val2[63];
    OpMod: is_result_negative <= val1[63];
    default: is_result_negative <= 0;
endcase
endfunction

endmodule
