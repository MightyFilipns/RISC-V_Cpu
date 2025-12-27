// `define XLEN 64
// `define REGLEN `XLEN - 1

module ALU_handler(clock, current_insn,/* reg_index1, reg_index2,*/ reg1, reg2, reset, PC, /*out_reg,*/ to_write, write_to_rd, done, illegal_insn, clear_illegal);
`include "Defines.v"
input wire clock;
input wire [31 : 0] current_insn;
output reg [`REGLEN : 0] to_write;
input wire [`REGLEN : 0] reg1;
input wire [`REGLEN : 0] reg2;
input wire reset;
input wire[63:0] PC;
output reg done;
output reg write_to_rd;
output reg illegal_insn;
input wire clear_illegal;

wire[2:0] f3 = current_insn[14:12];
wire[6:0] op_code = current_insn[6:0];

reg IsInp2Const = 0;
reg [63:0] inp2_const = 0;
wire [63:0] U_imm = {{32{current_insn[31]}}, current_insn[31:12], {12{1'b0}}};

wire [63:0] alu_input2 = IsInp2Const ? inp2_const : reg2;
wire [63:0] alu_input1 = op_code == `LUI ||  op_code == `AUIPC ? U_imm : reg1;

reg input_signed1 = 0;
reg input_signed2 = 0;

reg [3:0] alu_op = 7;
reg alu_high_bits = 0;
reg alu_32 = 0;

wire done_alu;
reg reset_alu = 0;

reg[`REGLEN : 0] alu_res; 

ALU alu
(
    .clk(clock),
    .val1(alu_input1),
    .val2(alu_input2),
    .val1_signed(input_signed1),
    .val2_signed(input_signed2),
    .outval(alu_res),
    .operation(alu_op),
    .return_32bit(alu_32),
    .return_high_bits(alu_high_bits),
    .done(done_alu),
    .reset(reset_alu)
);

always_comb begin
    if(op_code == `WIDE_IMM_REG || op_code == `WIDE_REG_REG)
        to_write = {{32{alu_res[31]}}, alu_res[31:0]};
    else
        to_write = alu_res;
end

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
                write_to_rd <= 1;
                state <= Idle;
                done <= 1;
            end
        end
    endcase
end
function void DecodeALU_func;
    if(DecodeOP_CODE()) begin
        reset_alu <= 1;
        state <= ALU_RESET;
    end else begin
        illegal_insn <= 1;
        state <= Idle;
    end
endfunction

function bit DecodeOP_CODE;
unique case(op_code)
    `REG_IMM: begin DecodeREG_IMM(); return 1; end
    `REG_REG: begin DecodeREG_REG(); return 1; end
    `WIDE_IMM_REG: begin DecodeWideREG_IMM(); return 1; end
    `WIDE_REG_REG: begin DecodeWideREG_REG(); return 1; end
    `LUI: begin DecodeLUI(); return 1; end
    `AUIPC: begin DecodeAUIPC(); return 1; end
    default: return 0;
endcase
endfunction

function void DecodeLUI();
    alu_32 <= 0;
    alu_op <= OpAdd;
    IsInp2Const <= 1;
    inp2_const <= 0;
endfunction

function void DecodeAUIPC();
    alu_32 <= 0;
    alu_op <= OpAdd;
    IsInp2Const <= 1;
    inp2_const <= PC;
endfunction

// WIDE handlers
function void DecodeWideREG_REG();
    SetALU_OP_wide(1);
    alu_32 <= 1;
    IsInp2Const <= 0;
endfunction

function void DecodeWideREG_IMM;
    SetALU_OP_wide(0);
    alu_32 <= 1;
    IsInp2Const <= 1;
    inp2_const <= GetWideREG_IMM_const();
endfunction

// Nomral handlers
function void DecodeREG_REG;
    SetALU_OP(1);
    alu_32 <= 0;
    IsInp2Const <= 0;
endfunction

function void DecodeREG_IMM;
    SetALU_OP(0);
    alu_32 <= 0;
    IsInp2Const <= 1;
    inp2_const <= GetREG_IMM_const();
endfunction

// Insn const parsers
function reg[63:0] GetREG_IMM_const;
case(f3)
    `SRL_SRA: GetREG_IMM_const = {{58{1'b0}}, current_insn[25:20]};
    `SLL: GetREG_IMM_const = {{58{1'b0}}, current_insn[25:20]};
    default: GetREG_IMM_const = {{52{current_insn[31]}}, current_insn[31:20]};
    // TODO: further validation?
endcase
endfunction

function reg[63:0] GetWideREG_IMM_const;
case(f3)
    `ADD_SUB: GetWideREG_IMM_const = {{52{current_insn[31]}}, current_insn[31:20]};
    default: GetWideREG_IMM_const = {{59{1'b0}}, current_insn[24:20]};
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
