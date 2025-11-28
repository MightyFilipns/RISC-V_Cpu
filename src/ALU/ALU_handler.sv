// `define XLEN 64
// `define REGLEN `XLEN - 1

module ALU_handler(clock, current_insn,/* reg_index1, reg_index2,*/ reg1, reg2, reset, PC, /*out_reg,*/ to_write, write_to_rd, done, illegal_insn, clear_illegal);
`include "Defines.v"
input wire clock;
input wire [31 : 0] current_insn;
//output wire [4 : 0] reg_index1;
//output wire [4 : 0] reg_index2;
//output wire [4 : 0] out_reg;
output wire [`REGLEN : 0] to_write;
input wire [`REGLEN : 0] reg1;
input wire [`REGLEN : 0] reg2;
input wire reset;
input wire[63:0] PC;
output reg done;
output reg write_to_rd;
output reg illegal_insn;
input wire clear_illegal;

wire[63:0] u_imm = { {12{1'b0}}, current_insn[31:12], {32{current_insn[31]}} };
wire[2:0] f3 = current_insn[14:12];
// wire[4:0] insn_reg1 = current_insn[19:15];
wire[6:0] op_code = current_insn[6:0];

wire[4:0] reg_source1 = current_insn[19:15];
wire[4:0] reg_source2 = current_insn[24:20];
// wire[4:0] reg_dest = current_insn[11:7];


reg IsInp2Const = 0;
reg [63:0] inp2_const = 0;

wire [63:0] alu_input2 = IsInp2Const ? inp2_const : reg2;

// wire [63:0] alu_out;

reg input_signed1 = 0;
reg input_signed2 = 0;

reg [3:0] alu_op = 7;
reg alu_high_bits = 0;
reg alu_32 = 0;

wire done_alu;
reg reset_alu = 0;

ALU alu
(
    .clk(clock),
    .val1(reg1),
    .val2(alu_input2),
    .val1_signed(input_signed1),
    .val2_signed(input_signed2),
    .outval(to_write),
    .operation(alu_op),
    .return_32bit(alu_32),
    .return_high_bits(alu_high_bits),
    .done(done_alu),
    .reset(reset_alu)
);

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

typedef enum bit[2:0]
{
    Idle,
    DecodeALU,
    ALU_RESET,
    WaitALU
} alu_hdl_e;

alu_hdl_e state = Idle;

always @(posedge clock) begin
if(done)
    done <= 0;
if(reset)
    state <= DecodeALU;
if(clear_illegal)
    illegal_insn <= 0;
else
    unique case(state)
        Idle: begin end
        DecodeALU: DecodeALU_func();
        ALU_RESET: begin
            reset_alu <= 1;
            state <= WaitALU;
        end
        WaitALU: begin
            reset_alu <= 0;
            if (done_alu) begin
                // to_write <= alu_out;
                // out_reg <= reg_dest;
                write_to_rd <= 1;
                state <= Idle;
                done <= 1;
            end
        end
    endcase
end
function void DecodeALU_func;
    unique case(op_code)
        `REG_IMM: DecodeREG_IMM();
        `REG_REG: DecodeREG_REG();
        `WIDE_IMM_REG: DecodeWideREG_IMM();
        `WIDE_REG_REG: DecodeWideREG_REG();
        `LUI: DecodeLUI();
        `AUIPC: DecodeAUIPC();
        default: illegal_insn <= 1;
    endcase
    reset_alu <= 1;
    state <= ALU_RESET;
endfunction

function void DecodeLUI();
    alu_32 <= 0;
    alu_op <= OpAdd;
    // reg_index1 <= reg_source1;
    IsInp2Const <= 1;
    inp2_const <= 0;
endfunction

function void DecodeAUIPC();
    alu_32 <= 0;
    alu_op <= OpAdd;
    //reg_index1 <= reg_source1;
    IsInp2Const <= 1;
    inp2_const <= PC;
endfunction

// WIDE handlers
function void DecodeWideREG_REG();
    SetALU_OP_wide(1);
    alu_32 <= 1;
    //reg_index1 <= reg_source1;
    //reg_index2 <= reg_source2;
    IsInp2Const <= 0;
endfunction

function void DecodeWideREG_IMM;
    SetALU_OP_wide(0);
    alu_32 <= 1;
    IsInp2Const <= 1;
    inp2_const <= {{59{1'b0}}, current_insn[24:20]};
    //reg_index1 <= reg_source1;
endfunction

// Nomral handlers
function void DecodeREG_REG;
    SetALU_OP(1);
    alu_32 <= 0;
    //reg_index1 <= reg_source1;
    //reg_index2 <= reg_source2;
    IsInp2Const <= 0;
endfunction

function void DecodeREG_IMM;
    SetALU_OP(0);
    alu_32 <= 0;
    IsInp2Const <= 1;
    inp2_const <= GetREG_IMM_const();
    //reg_index1 <= reg_source1;
endfunction

// Insn const parsers
function reg[63:0] GetREG_IMM_const;
case(op_code)
    `SRL_SRA: GetREG_IMM_const = {{59{1'b0}}, current_insn[24:20]};
    `SLL: GetREG_IMM_const = {{59{1'b0}}, current_insn[24:20]};
    default: GetREG_IMM_const = {{52{1'b0}},current_insn[31:20]};
    // TODO: further validation?
endcase
endfunction

function reg[63:0] GetWideREG_IMM_const;
case(op_code)
    `ADD_SUB: GetWideREG_IMM_const = {{59{1'b0}}, current_insn[24:20]};
    default: GetWideREG_IMM_const = {{52{1'b0}}, current_insn[31:20]};
    // TODO: further validation?
endcase
endfunction

function void SetALU_OP;
input is_reg_reg;
begin
    unique case(f3)
    `SLL: alu_op <= OpShiftLeft;
    `SRL_SRA: alu_op <= current_insn[30] ? OpShiftRightArthimetic : OpShiftRight;
    `ADD_SUB: alu_op <= is_reg_reg ? (current_insn[30] ? OpSub : OpAdd) : OpAdd;
    `SLT: alu_op <= OpSetLessThan;
    `SLTU: alu_op <= OpSetLessThanUnsigned;
    `AND: alu_op <= OpAnd;
    `XOR: alu_op <= OpXor;
    `OR: alu_op <= OpOr;
    endcase
    alu_32 <= 0;
end
endfunction

function void SetALU_OP_wide;
input is_reg_reg;
begin
    unique case(f3)
    `SLL: alu_op <= OpShiftLeft;
    `SRL_SRA: alu_op <= current_insn[30] ? OpShiftRightArthimetic : OpShiftRight;
    `ADD_SUB: alu_op <= is_reg_reg ? (current_insn[30] ? OpSub : OpAdd) : OpAdd;
    endcase
    alu_32 <= 1;
end
endfunction

endmodule
