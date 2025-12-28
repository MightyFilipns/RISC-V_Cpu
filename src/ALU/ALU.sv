// ALU hardcoded to 64bits

// TODO: add 32bit mode
module ALU(clk, val1, val2, val1_signed, val2_signed, outval, operation, done, reset, return_32bit, return_high_bits);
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

always @(posedge clk) begin
    if(done)
        done <= 0;
    if(reset)
        state <= Init;
    unique case(state)
    Idle: begin /* Do nothing */ end
    Init: begin
        unsigned_val1[63:0] <= ((val1_signed && val1[63]) ? (~val1 + 1) : val1) & mask32bit;
        unsigned_val2[63:0] <= ((val2_signed && val2[63]) ? (~val2 + 1) : val2) & mask32bit;
        special_case <= 0;
        state <= Calculate;
    end
    Calculate: begin
    if(is_signed_res)
        DetermineSign();
    else
        is_result_negative <= 0;
    unique case(operation)
    OpMul: unsigned_result <= MUL();
    OpDiv: unsigned_result[63:0] <= DIV();
    OpMod: unsigned_result[63:0] <= MOD();
    OpShiftRight: unsigned_result[63:0] <= SRL();
    OpShiftRightArthimetic: unsigned_result[63:0] <= SRA();
    OpShiftLeft: unsigned_result[63:0] <= SLL();
    OpAdd: unsigned_result[64:0] <= val1 + val2;
    OpSub: unsigned_result[64:0] <= return_32bit ? {{33{1'b0}}, val1[31:0] - val2[31:0]} : val1 - val2;
    OpSetLessThan: unsigned_result[63:0] <= {{63{1'b0}}, return_32bit ? $signed(val1[31:0]) < $signed(val2[31:0]) : $signed(val1) < $signed(val2)};
    OpSetLessThanUnsigned: unsigned_result[63:0] <= {{63{1'b0}}, $unsigned(unsigned_val1) < $unsigned(unsigned_val2)};
    OpAnd: unsigned_result[63:0] <= val1 & val2;
    OpOr: unsigned_result[63:0] <= val1 | val2;
    OpXor: unsigned_result[63:0] <= val1 ^ val2;
    default: begin end
    endcase
        state <= Finalize;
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

function automatic [127:0] MUL();
    reg [127:0] temp;
    temp = $unsigned(unsigned_val1) * $unsigned(unsigned_val2);
    if(val1_signed && !val2_signed && val1[63]) begin
        return ~temp + 1;
    end else begin
        return temp;
    end
endfunction

// TODO: properly check for signed overflow
function automatic [63:0] MOD();
    if(unsigned_val2[63:0] == 0)
        return unsigned_val1[63:0];
    else if(unsigned_val1[63] == 1 && unsigned_val1[62:0] == 0 && &unsigned_val2[63:0] == 1 && val1_signed)
        return 0;
    else
        return $unsigned(unsigned_val1[63:0]) % $unsigned(unsigned_val2[63:0]);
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
        res = $unsigned(unsigned_val1[63:0]) / $unsigned(unsigned_val2[63:0]);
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

function automatic [63:0] SRL();
    reg[63:0] inp1;
    reg[5:0] sh;
    reg[63:0] res;
    inp1 = return_32bit ? {{32{1'b0}}, unsigned_val1[31:0]} : unsigned_val1;
    sh = return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];
    res = inp1 >> sh;
    return return_32bit ? {{32{res[31]}}, res[31:0]} : res;
endfunction

function automatic [63:0] SLL();
    reg[63:0] inp1;
    reg[5:0] sh;
    reg[63:0] res;
    inp1 = return_32bit ? {{32{1'b0}}, unsigned_val1[31:0]} : unsigned_val1;
    sh = return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];
    res = inp1 << sh;
    return return_32bit ? {{32{res[31]}}, res[31:0]} : res;
endfunction

function automatic [63:0] SRA();
    reg[63:0] inp1;
    reg[5:0] sh;
    reg[63:0] res;
    inp1 = return_32bit ? {{32{unsigned_val1[31]}}, unsigned_val1[31:0]} : unsigned_val1;
    sh = return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];
    res = $signed(inp1) >>> sh;
    return return_32bit ? {{32{res[31]}}, res[31:0]} : res;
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
