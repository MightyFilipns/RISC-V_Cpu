module BranchUnit(clock, current_insn, reg1, reg2, reset, PC, new_PC, new_Rd, write_rd, done, illegal_insn, clear_illegal);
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

wire [63:0] i_imm = { {52{current_insn[31]}}, current_insn[31:20]};
wire [63:0] b_imm = { {52{current_insn[31]}}, current_insn[7], current_insn[30:25], current_insn[11:8], 1'b0 };
wire [63:0] j_imm = { {44{current_insn[31]}}, current_insn[19:12], current_insn[20], current_insn[30:21], 1'b0};

wire LessU = reg1 < reg2;
wire LessS = $signed(reg1) < $signed(reg2);
wire Equal = reg1 == reg2;

wire [63:0] Pc_next = PC + 4;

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
    new_Rd <= Pc_next;
    done <= 1;
endfunction

function void HandleJAL();
    new_PC <= PC + j_imm;
    new_Rd <= Pc_next;
    done <= 1;
endfunction

reg calc_return = 0;
reg calc_res = 0;

function void HandleBranchInsn();
    if(calc_return) begin
        calc_res <= ReturnShouldBranch();
    end else begin
        if(calc_res)
            new_PC <= PC + b_imm;
        else
            new_PC <= Pc_next;

        done <= 1;
        calc_return <= 0;
    end


endfunction

function bit ReturnShouldBranch();
    unique case(current_insn[14:12])
    `BEQ: return Equal;
    `BNE: return !Equal;
    `BGE: return !LessS || Equal;
    `BGEU: return !LessU || Equal;
    `BLT: return LessS;
    `BLTU: return LessU;
    endcase
endfunction

endmodule
