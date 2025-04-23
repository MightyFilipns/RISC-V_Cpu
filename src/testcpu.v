module testcpu
(
   input wire a_Clock,

   output reg [7:0] a_WriteSize,
   output reg [63:0] a_ToWrite,
   output reg [63:0] a_Address,
   input reg [63:0] a_ReadResult
);
`include "Defines.v"

`define XLEN 64
`define REGLEN `XLEN - 1

`define FETCH 0
`define DECODE 1
`define EXE 2
`define MEM 3
`define WB 4

reg [3:0]decode_state = `FETCH;

reg[6:0] insn = 0;
// R type
reg[4:0] ris_rd = 0;
reg[2:0] ris_funct3 = 0;
reg[4:0] ris_rs1 = 0;
reg[4:0] ris_rs2 = 0;
reg[6:0] ris_funct7 = 0;

reg[`REGLEN:0] i_imm = 0;

reg [`REGLEN:0] registers[31];
`ifndef SYNTHESIS
initial registers[2] = 2500;  // Stack pointer
initial registers[1] = 1500;  // Return pointer
initial registers[10] = 2;  // First func argument  b
initial registers[11] = 1;  // Second func argument f
`endif

reg[`REGLEN:0] u_imm;

reg[`REGLEN:0] pc = 0;
reg[`REGLEN:0] old_pc = 1;  // Intentionally to prevent pc from being incremented for the first insn

reg[`REGLEN:0] j_imm;

reg[`REGLEN:0] b_imm;

reg[`REGLEN:0] s_imm;

reg[`REGLEN:0] NewRDVal = 0;
reg write_to_rd = 0;
reg [`REGLEN:0] a_ToDecode;

reg[31:0] bit32_temp = 0;

always @(posedge a_Clock) begin
    unique case (decode_state)
        `FETCH: begin
            decode_state <= `DECODE;
            a_WriteSize <= 0;
            write_to_rd <= 0;
            // a_ReadSize <= 4;
            if (pc == old_pc) begin
                a_Address <= pc + 4;
                pc <= pc + 4;
                old_pc <= pc + 4;
            end else begin
                a_Address <= pc;
                old_pc <= pc;
            end
        end
        `DECODE: begin
            DecodeInsn();
            decode_state <= `EXE;
            //$display("todecode %0X", a_ToDecode);
        end
        `EXE: begin
            EXECUTE();
            decode_state <= `MEM;
        end
        `MEM: begin
            if (insn == `LOAD) begin
                write_to_rd <= 1;
                unique case (ris_funct3)
                `LB: begin
                    NewRDVal <= (a_ReadResult & 'h000000FF);
                    NewRDVal[63:8] <= {56{a_ReadResult[7]}};
                end
                `LH: begin
                    NewRDVal <= (a_ReadResult & 'h0000FFFF);
                    NewRDVal[63:16] <= {48{a_ReadResult[15]}};
                end
                `LW:  begin
                    NewRDVal <= (a_ReadResult & 64'hFFFFFFFF);
                    NewRDVal[63:32] <= {32{a_ReadResult[31]}};
                end
                `LD: NewRDVal <= a_ReadResult;
                `LBU: NewRDVal <= a_ReadResult & 'h000000FF;
                `LHU: NewRDVal <= a_ReadResult & 'h0000FFFF;
                `LWU: NewRDVal <= a_ReadResult & 64'hFFFFFFFF;
                endcase
            end
            decode_state <= `WB;
        end
        `WB: begin
            if (write_to_rd && (ris_rd != 0))
                registers[ris_rd] <= NewRDVal;
            decode_state <= `FETCH;
        end
    endcase
end

task static DecodeInsn();
    // In this state the a_ReadResult is always the next insn
    a_ToDecode = a_ReadResult;
    insn <= a_ToDecode[0+:7];
    // R type
    ris_rd <= a_ToDecode[11:7];
    ris_funct3 <= a_ToDecode[14:12];
    ris_rs1 <= a_ToDecode[19:15];
    ris_rs2 <= a_ToDecode[24:20];
    ris_funct7 <= a_ToDecode[31:25];


    s_imm[0] <= a_ToDecode[7];
    s_imm[4:1] <= a_ToDecode[11:8];
    s_imm[11:05] <= a_ToDecode[31:25];
    s_imm[63:11] <= {53{a_ToDecode[31]}};

    i_imm[11:0] <= a_ToDecode[31:20];
    i_imm[63:11] <= {53{a_ToDecode[31]}};

    u_imm[11:0] <= 0;
    u_imm[31:12] <= a_ToDecode[31:12];
    u_imm[63:32] <= {32{a_ToDecode[31]}};

    j_imm[0] <= 0;
    j_imm[4:1] <= a_ToDecode[24:21];
    j_imm[10:5] <= a_ToDecode[30:25];
    j_imm[11] <= a_ToDecode[20];
    j_imm[19:12] <= a_ToDecode[19:12];
    j_imm[63:20] <= {44{a_ToDecode[31]}};

    b_imm[0] <= 0;
    b_imm[4:1] <= a_ToDecode[11:8];
    b_imm[10:5] <= a_ToDecode[30:25];
    b_imm[11] <= a_ToDecode[7];
    b_imm[63:12] <= {52{a_ToDecode[31]}};
endtask
task static EXECUTE();
$display("Executing insn %0b - %0d", insn, pc - 4);
unique case (insn)
    `LUI: begin
        write_to_rd <= 1;
        NewRDVal <= u_imm;
    end
    `AUIPC: begin
        NewRDVal <= pc + u_imm;
        write_to_rd <= 1;
    end
    `JAL: begin
        write_to_rd <= 1;
        NewRDVal <= pc + 4;
        pc <= pc + j_imm;
    end
    `JALR: begin
        write_to_rd <= 1;
        NewRDVal <= pc + 4;
        pc <= (registers[ris_rs1] + i_imm) & (~1);
        //$display("---JALR--- rs1: %0d, rd: %0d, imm %0d, funct3 %0d", ris_rs1, ris_rd, i_imm, ris_funct3);
        $display("RetVal1: %d, RetVal2: %0d", $signed(registers[10]), registers[11]);
        CheckIsFourByteAligned(pc);
    end
    `BRANCH: begin
        ExecuteBranch();
    end
    `LOAD: begin  // Load insn handling
        a_WriteSize <= 0;
        a_Address <= registers[ris_rs1] + i_imm;
    end
    `STORE: begin  // Store insn handling
        a_Address <= registers[ris_rs1] + s_imm;
        a_ToWrite <= registers[ris_rs2];
        unique case (ris_funct3)
        `SB: a_WriteSize <= 8;
        `SH: a_WriteSize <= 16;
        `SW: a_WriteSize <= 32;
        `SD: a_WriteSize <= 64;
        endcase
    end
    `REG_IMM: begin  // Register immediate insn handling
        ExecuteRegImm();
    end
    `WIDE_IMM_REG: begin
        ExecuteWideRegReg();
    end
    `WIDE_REG_REG:begin
        ExecuteWideRegImm();
    end
    `REG_REG: begin
        ExecuteRegReg();
    end
    `MISC_MEM: begin
        // TODO: implemented when needed
    end
    `SYSTEM: begin
        // TODO: implemented when needed
    end
    `ifndef SYNTHESIS
    default: $finish(); // TODO: throw invalid insn exception
    `endif
endcase
endtask
task static ExecuteWideRegReg();
    write_to_rd <= 1;
    unique case (ris_funct3)
    `ADD_SUB: begin
        bit32_temp <= i_imm[31:0] + registers[ris_rs1][31:0];
    end
    `SLL: begin
        bit32_temp <= registers[ris_rs1][31:0] << i_imm[4:0];
    end
    `SRL_SRA: begin
        if (a_ToDecode[30]) begin
            bit32_temp <= $signed(registers[ris_rs1][31:0]) >>> i_imm[4:0];
        end else begin
            bit32_temp <= registers[ris_rs1][31:0] >> i_imm[4:0];
        end
    end
    endcase
    NewRDVal[31:0] <= bit32_temp[31:0];
    NewRDVal[63:32] <= {32{bit32_temp[31]}};
endtask



task static ExecuteWideRegImm();
    write_to_rd <= 1;
    unique case (ris_funct3)
    `ADD_SUB: begin
        if (a_ToDecode[30]) begin
            bit32_temp <= registers[ris_rs1][31:0] - registers[ris_rs2][31:0];
        end else begin
            bit32_temp <= registers[ris_rs1][31:0] + registers[ris_rs2][31:0];
        end
    end
    `SLL: begin
        bit32_temp <= registers[ris_rs1][31:0] << registers[ris_rs2][31:0];
    end
    `SRL_SRA: begin
        if (a_ToDecode[30]) begin
            bit32_temp <= registers[ris_rs1][31:0] >>> registers[ris_rs2][31:0];
        end else begin
            bit32_temp <= registers[ris_rs1][31:0] >> registers[ris_rs2][31:0];
        end
    end
    endcase
    NewRDVal[31:0] <= bit32_temp[31:0];
    NewRDVal[63:32] <= {32{bit32_temp[31]}};
endtask

task static ExecuteRegImm();
    write_to_rd <= 1;
    unique case (ris_funct3)
    `ADD_SUB: begin  // Immediate sub does not exist
        NewRDVal <= registers[ris_rs1] + i_imm;
    end
    `SLT: begin
        if ($signed(registers[ris_rs1]) < $signed(i_imm))
            NewRDVal <= 1;
        else
            NewRDVal <= 0;
    end
    `SLTU: begin
        if ($unsigned(registers[ris_rs1]) < $unsigned(i_imm))
            NewRDVal <= 1;
        else
            NewRDVal <= 0;
    end
    `AND: begin
        NewRDVal <= registers[ris_rs1] & i_imm;
    end
    `OR: begin
        NewRDVal <= registers[ris_rs1] | i_imm;
    end
    `XOR: begin
        NewRDVal <= registers[ris_rs1] ^ i_imm;
    end
    `SLL: begin
        NewRDVal <= registers[ris_rs1] << i_imm[5:0];
    end
    `SRL_SRA: begin
        if (a_ToDecode[30]) begin
            NewRDVal <= $signed(registers[ris_rs1]) >>> i_imm[5:0];
        end else begin
            NewRDVal <= registers[ris_rs1] >> i_imm[5:0];
        end
    end
    endcase
endtask

// function automatic void WrireRD(input reg[`REGLEN:0] NewVal);
//     NewRDVal <= NewRDVal;
//     write_to_rd <= 1;
// endfunction

task static ExecuteRegReg();
    write_to_rd <= 1;
    unique case (ris_funct3)
        `ADD_SUB: begin
            if (a_ToDecode[30] == 1) begin
                NewRDVal <= registers[ris_rs1] - registers[ris_rs2];
            end else begin
                NewRDVal <= registers[ris_rs1] + registers[ris_rs2];
            end
        end
        `SLL: begin
            NewRDVal <= registers[ris_rs1] << registers[ris_rs2];
        end
        `SRL_SRA: begin
            if (a_ToDecode[30]) begin
                NewRDVal <= registers[ris_rs1] >>> registers[ris_rs2];
            end else begin
                NewRDVal <= registers[ris_rs1] >> registers[ris_rs2];
            end
        end
        `SLT: begin
            if ($signed(registers[ris_rs1]) < $signed((registers[ris_rs2])))
                NewRDVal <= 1;
            else
                NewRDVal <= 0;
        end
        `SLTU: begin
            if ($unsigned(registers[ris_rs1]) < $unsigned(registers[ris_rs2]))
                NewRDVal <= 1;
            else
                NewRDVal <= 0;
        end
        `AND: begin
            NewRDVal <= registers[ris_rs1] & registers[ris_rs2];
        end
        `OR: begin
            NewRDVal <= registers[ris_rs1] | registers[ris_rs2];
        end
        `XOR: begin
            NewRDVal <= registers[ris_rs1] ^ registers[ris_rs2];
        end
    endcase
endtask



task static ExecuteBranch();
    unique case (ris_funct3) // Branch insn handling
    `BEQ: begin
        if (registers[ris_rs1] == registers[ris_rs2])
            DoBranch();
    end
    `BNE: begin
        if (registers[ris_rs1] != registers[ris_rs2])
            DoBranch();
    end
    `BLT: begin
        if ($signed(registers[ris_rs1]) < $signed(registers[ris_rs2]))
            DoBranch();
    end
    `BLTU: begin
        if ($unsigned(registers[ris_rs1]) < $unsigned(registers[ris_rs2]))
            DoBranch();
    end
    `BGE: begin
        if ($signed(registers[ris_rs1]) > $signed(registers[ris_rs2]))
            DoBranch();
    end
    `BGEU: begin
        if ($unsigned(registers[ris_rs1]) > $unsigned(registers[ris_rs2]))
            DoBranch();
    end
    endcase
endtask


// TODO: see if these functions can be declared as static

function automatic void DoBranch();
begin
    $display("Branch to %0d, branch offset: %0d", pc + b_imm, b_imm);
    pc <= pc + b_imm;
    CheckIsFourByteAligned(pc);
end
endfunction


function automatic void CheckIsFourByteAligned(reg [`REGLEN:0] addr);
begin
    if ((addr & 3) != 0) begin
        // TODO: raise addr not aligned exception unless 16 bit insn are enabled
    end
end
endfunction


endmodule
