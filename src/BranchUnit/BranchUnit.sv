module BranchUnit(clock, current_insn, reg1, reg2, reset, PC, new_PC, new_Rd, write_rd, done, illegal_insn, clear_illegal);
`ifdef VERILATOR
    `include "Defines.v"
`else
    `include "../Defines.v"
`endif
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

reg LessU = 0;
reg LessS = 0;
reg Equal = 0;
reg IsZero = 0;

wire [63:0] Pc_next = PC + 4;

typedef enum bit[1 : 0]
{
    Idle,
    DoCompare,
    SetPc
} branch_unit_state_e;

branch_unit_state_e state = Idle;

reg [1:0] c_insn = 0;

always @(posedge clock) begin
    if(done)
        done <= 0;
    if(clear_illegal)
        illegal_insn <= 0;
    if(reset) begin
        c_insn <= 0;
        unique case(current_insn[6:0])
            `BRANCH: HandleBranchInsn();
            `JAL: HandleJAL();
            `JALR: HandleJALR();
        default: begin
            unique casez(current_insn[15:0])
                 /*   `C_J: begin
                        write_rd <= 0;
                        new_PC <= PC + `C_J_IMM;
                        done <= 1;
                    end
                    `C_JR: begin
                        new_PC <= {{reg1}[63:1], 1'b0};;
                        done <= 1;
                        write_rd <= 0;
                    end
                    `C_JALR: begin
                        if(reg1 != 0) begin
                            new_PC <= {{reg1}[63:1], 1'b0};
                            new_Rd <= PC + 2;
                            done <= 1;
                            write_rd <= 1;
                        end
                    end
                    `C_BEQZ: begin
                        state <= DoCompare;
                        write_rd <= 0;
                        c_insn <= 1;
                    end
                    `C_BNEZ: begin
                        state <= DoCompare;
                        write_rd <= 0;
                        c_insn <= 2;
                    end*/
                default: illegal_insn <= 1;
            endcase   
        end
        endcase
        //write_rd <= current_insn[6:0] == `JALR || current_insn[6:0] == `JAL;
    end
    unique case(state)
    Idle: begin end
    DoCompare: begin
        LessU <= reg1 < reg2;
        LessS <= $signed(reg1) < $signed(reg2);
        Equal <= reg1 == reg2;
        IsZero <= reg1 == 0;
        state <= SetPc;
    end
    SetPc: begin
        if(ReturnShouldBranch())
            new_PC <= PC + (c_insn == 0 ? b_imm : `C_BRANCH_IMM);
        else
            new_PC <= c_insn == 0 ? Pc_next : PC + 2;

        done <= 1;
        state <= Idle;
    end
    default: begin end
    endcase
end

logic[63:0] tmp1;
always_comb begin
    tmp1 = {reg1 + i_imm};
end

function void HandleJALR();
    new_PC <= {tmp1[63:1], 1'b0};
    new_Rd <= Pc_next;
    done <= 1;
    write_rd <= 1;
endfunction

function void HandleJAL();
    new_PC <= PC + j_imm;
    new_Rd <= Pc_next;
    done <= 1;
    write_rd <= 1;
endfunction

function void HandleBranchInsn();
    state <= DoCompare;
    write_rd <= 0;
endfunction

function bit ReturnShouldBranch();
    if(c_insn == 0)
        unique case(current_insn[14:12])
            `BEQ: return Equal;
            `BNE: return !Equal;
            `BGE: return !LessS || Equal;
            `BGEU: return !LessU || Equal;
            `BLT: return LessS;
            `BLTU: return LessU;
            default: return 1'bX;
        endcase
    else if(c_insn == 1)
        return IsZero;
    else if(c_insn == 2)
        return !IsZero;
    else
        return 1'bX;
endfunction

endmodule
