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
        sh_inp1 <= return_32bit ? {{32{1'b0}}, unsigned_val1[31:0]} : unsigned_val1;
        sh_amt <= return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];
        special_case <= 0;
        state <= Calculate;
    end
    Calculate: begin
    if(is_signed_res)
        DetermineSign();
    else
        is_result_negative <= 0;
        unique case(operation)
            OpMul:                  begin MUL(); mul_state <= mul_St1; end
            OpDiv:                  unsigned_result[63:0]  <= DIV();
            OpMod:                  unsigned_result[63:0]  <= MOD();
            OpShiftRight,
            OpShiftLeft,
            OpShiftRightArthimetic: begin LogicShifter(operation == OpShiftLeft, operation == OpShiftRightArthimetic); sh_state <= St1; end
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

typedef enum bit[1 : 0]
{
    Idle_shifter,
    St1,
    St2,
    St3
} shifter_state_e;

shifter_state_e sh_state = Idle_shifter;


reg[63:0] pre;
reg[63:0] res;
task automatic LogicShifter(input is_left, input arth);
    logic[63:0] res2;
    logic [63:0] s0, s1, s2, s3, s4;
    
    case(sh_state)
        Idle_shifter: begin end
        St1: begin
                for (integer i = 0; i < 64; i = i + 1)
                    pre[i] = is_left ? sh_inp1[64-1-i] : sh_inp1[i];
            
            sh_state <= St2;
        end
        St2: begin
            s0 = sh_amt[0] ? {{1{pre[63]}},        pre[63:1]} : pre;
            s1 = sh_amt[1] ? {{2{pre[63]}},         s0[63:2]} : s0;
            s2 = sh_amt[2] ? {{4{pre[63]}},         s1[63:4]} : s1;
            s3 = sh_amt[3] ? {{8{pre[63]}},         s1[63:8]} : s2;
            s4 = sh_amt[4] ? {{16{pre[63]}},        s1[63:16]} : s3;
            res <= sh_amt[5] ? {{32{pre[63]}},       s1[63:32]} : s4;
            sh_state <= St3;
        end
        St3: begin
            for (integer i = 0; i < 64; i = i + 1)
                res2[i] = is_left ? res[64-1-i] : res[i];
            
            unsigned_result[63:0] <= res2;
            sh_state <= Idle_shifter;
            state <= Finalize;
        end
    endcase
endtask

typedef enum bit[1 : 0]
{
    Idle_mult,
    mul_St1,
    mul_St2
} mult_state_e;

mult_state_e mul_state = Idle_mult;

reg [127:0] mult_temp;
task automatic MUL();
    case(mul_state)
        Idle_shifter: begin end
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
            mul_state <= Idle_mult;
        end
    endcase
endtask

// TODO: properly check for signed overflow
function automatic [63:0] MOD();
    if(unsigned_val2[63:0] == 0)
        return unsigned_val1[63:0];
    else if(unsigned_val1[63] == 1 && unsigned_val1[62:0] == 0 && &unsigned_val2[63:0] == 1 && val1_signed)
        return 0;
    else
        return 0; //$unsigned(unsigned_val1[63:0]) % $unsigned(unsigned_val2[63:0]);
endfunction

function automatic [63:0] DIV();
    reg [63:0] lval1;
    reg [63:0] lval2;
    reg [63:0] res;
    lval1 = return_32bit ? {{32{1'b0}}, unsigned_val1[31:0]} : unsigned_val1;
    lval2 = return_32bit ? {{32{1'b0}}, unsigned_val2[31:0]} : unsigned_val2;

    if(lval2[63:0] == 0) begin
        res = 64'hFF_FF_FF_FF_FF_FF_FF_FF;
        special_case <= 1;
    end
    else if (SignedOverFlow(lval1, lval2)) begin
        res = return_32bit ? {{32{1'b0}}, 1'b1, {31{1'b0}}} : {1'b1, {63{1'b0}}};
        special_case <= 1;
    end else begin
        res = 0; //$unsigned(unsigned_val1[63:0]) / $unsigned(unsigned_val2[63:0]);
    end
    return return_32bit ? {{32{1'b0}}, res[31:0]} : res;
endfunction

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
    return {{63{1'b0}}, return_32bit ? $signed(val1[31:0]) < $signed(val2[31:0]) : $signed(val1) < $signed(val2)};
endfunction

function automatic [63:0] SLTU();
    return {{63{1'b0}}, $unsigned(unsigned_val1) < $unsigned(unsigned_val2)};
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
