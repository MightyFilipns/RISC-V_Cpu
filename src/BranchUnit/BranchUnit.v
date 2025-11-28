module BranchUnit(clock, current_insn, reg1, reg2, reset, PC, new_PC, new_Rd, write_rd, /*dest_reg,*/ done, illegal_insn, clear_illegal);
`include "Defines.v"
input wire clock;
input wire [31 : 0] current_insn;
input wire reset;
input wire[63:0] PC;
output reg[63:0] new_PC;
input wire [`REGLEN : 0] reg1;
input wire [`REGLEN : 0] reg2;
output reg done;
output reg [63 : 0] new_Rd;
output reg write_rd;
output reg illegal_insn;
input wire clear_illegal;
// output reg [4 : 0] dest_reg;

wire [4:0] rd = current_insn[11:7];
wire [63:0] i_imm = {current_insn[31:20], {52{current_insn[31]}} };
wire [63:0] j_imm = {1'b0, current_insn[11:8], current_insn[30:25], current_insn[7], {52{current_insn[31]}} };
wire [63:0] branch_offset = {1'b0, current_insn[11:8], current_insn[30:25], current_insn[7], {52{current_insn[31]}}};
wire LessU = reg1 < reg2;
wire LessS = $signed(reg1) < $signed(reg2);
wire Equal = reg1 == reg2;

reg should_branch;
// assign new_PC = should_branch ? PC + branch_offset : PC;
// assign write_rd = current_insn[6:0] == `JALR || current_insn[6:0] == `JAL;

typedef enum bit[1 : 0]
{
    Idle,
    Brnach
} branch_unit_state_e;

always @(posedge clock) begin
    if(done)
        done <= 0;
    if(clear_illegal)
        illegal_insn <= 0;
    if(reset) begin
        unique case(current_insn[6:0])
        `BRANCH: HandleBranchInsn();
        `JAL: HandleJAL();
        `JALR: HandleJALR();
        default: illegal_insn <= 1;
        endcase
        write_rd <= current_insn[6:0] == `JALR || current_insn[6:0] == `JAL;
    end
end

function void HandleJALR();
    new_PC <= (reg1 + i_imm) & ~1;
    new_Rd <= PC + 4;
endfunction

function void HandleJAL();
    new_PC <= PC + j_imm;
    new_Rd <= PC + 4;
endfunction

function void HandleBranchInsn();
    unique case(current_insn[14:12])
    `BEQ: should_branch <= Equal;
    `BNE: should_branch <= !Equal;
    `BGE: should_branch <= !(LessS || Equal);
    `BGEU: should_branch <= !(LessU || Equal);
    `BLT: should_branch <= LessS;
    `BLTU: should_branch <= LessU;
    endcase
    new_PC <= PC + branch_offset;
endfunction

endmodule
