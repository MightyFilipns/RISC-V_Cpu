module testcpu
(
   input wire a_Clock,

   output reg [5:0] a_WriteSize,
   output reg [31:0] a_ToWrite,
   // output reg [5:0] a_ReadSize,
   output reg [31:0] a_Address,
   input reg [31:0] a_ReadResult
);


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

reg[31:0] i_imm = 0;

reg [31:0] registers[31];
`ifndef SYNTHESIS
initial registers[2] = 2500;  // Stack pointer
initial registers[1] = 1500;  // Return pointer
initial registers[10] = 2;  // First func argument  b
initial registers[11] = 1;  // Second func argument f
`endif

reg[31:0] aupic_offset = 0;

reg[31:0] u_imm;

reg[31:0] pc = 0;
reg[31:0] old_pc = 1;  // Intentionally to prevent pc from being incremented for the first insn

reg[31:0] j_imm;

reg[31:0] b_imm;

reg[31:0] s_imm;

reg[31:0] NewRDVal = 0;
reg write_to_rd = 0;
reg [31:0] a_ToDecode;
`define LUI 'b0110111
`define AUIPC 'b0010111
`define JAL 'b1101111
`define JALR 'b1100111
`define BRANCH 'b1100011
`define LOAD 'b0000011
`define STORE 'b0100011
`define REG_IMM 'b0010011
`define REG_REG 'b0110011
`define FENCE_PAUSE 'b0001111
`define ECALL_EBREAK 'b1110011

// 64-bit
`define WIDE_IMM_REG 'b0011011
`define WIDE_REG_REG 'b0111011

// Funct3 for branch functions
`define BEQ 'b000
`define BNE 'b001
`define BLT 'b100
`define BGE 'b101
`define BLTU 'b110
`define BGEU 'b111

// Funct3 for load insn
`define LB 'b000
`define LH 'b001
`define LW 'b010
`define LBU 'b100
`define LHU 'b101
`define LWU 'b110 // 64-bit
`define LD 'b011 // 64-bit

// Funct3 for store insn
`define SB 'b000
`define SH 'b001
`define SW 'b010
`define SD 'b011 // 64-bit

// Funct3 for REG-IMM/REG-REG insns

`define ADD_SUB 'b000
`define SLT 'b010
`define SLTU 'b011
`define XOR 'b100
`define OR 'b110
`define AND 'b111
`define SLL 'b001
`define SRL_SRA 'b101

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
            s_imm[31:11] <= {21{a_ToDecode[31]}};

            i_imm[11:0] <= a_ToDecode[31:20];
            i_imm[31:11] <= {21{a_ToDecode[31]}};

            u_imm[11:0] <= 0;
            u_imm[31:12] <= a_ToDecode[31:12];

            j_imm[0] <= 0;
            j_imm[4:1] <= a_ToDecode[24:21];
            j_imm[10:5] <= a_ToDecode[30:25];
            j_imm[11] <= a_ToDecode[20];
            j_imm[19:12] <= a_ToDecode[19:12];
            j_imm[31:20] <= {12{a_ToDecode[31]}};

            b_imm[0] <= 0;
            b_imm[4:1] <= a_ToDecode[11:8];
            b_imm[10:5] <= a_ToDecode[30:25];
            b_imm[11] <= a_ToDecode[7];
            b_imm[31:12] <= {20{a_ToDecode[31]}};
            decode_state <= `EXE;
            //$display("todecode %0X", a_ToDecode);
        end
        `EXE: begin
            $display("Executing insn %0b - %0d", insn, pc - 4);
            unique case (insn)
                `LUI: begin
                    write_to_rd <= 1;
                    NewRDVal <= 0;
                    NewRDVal <= u_imm;
                end
                `AUIPC: begin
                    aupic_offset = u_imm;
                    aupic_offset = pc + aupic_offset;
                    NewRDVal <= aupic_offset;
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
                    if ((pc & ('b11)) != 0) begin
                        // TODO: addr misaligned exceptions unless 16 insns are enabled
                    end
                end
                `BRANCH: begin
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
                    endcase
                end
                `REG_IMM: begin  // Register immediate insn handling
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
                    NewRDVal <= registers[ris_rs1] << i_imm[4:0];
                end
                `SRL_SRA: begin
                    if (a_ToDecode[30]) begin
                        NewRDVal <= $signed(registers[ris_rs1]) >>> i_imm[4:0];
                    end else begin
                        NewRDVal <= registers[ris_rs1] >> i_imm[4:0];
                    end
                end
                endcase
                end
                `REG_REG: begin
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
                end
            `FENCE_PAUSE: begin
                // TODO: implemented when needed
            end
            `ECALL_EBREAK: begin
                // TODO: implemented when needed
            end
            `ifndef SYNTHESIS
            default: $finish(); // TODO: throw invalid insn exception
            `endif
            endcase
            decode_state <= `MEM;
        end
        `MEM: begin
            if (insn == `LOAD) begin
                write_to_rd <= 1;
                unique case (ris_funct3)
                `LB: begin
                    NewRDVal <= (a_ReadResult & 'h000000FF);
                    NewRDVal[31:8] <= {24{a_ReadResult[8]}};
                end
                `LH: begin
                    NewRDVal <= (a_ReadResult & 'h0000FFFF);
                    NewRDVal[31:16] <= {16{a_ReadResult[16]}};
                end
                `LW: NewRDVal <= a_ReadResult;
                `LBU: NewRDVal <= a_ReadResult & 'h000000FF;
                `LHU: NewRDVal <= a_ReadResult & 'h0000FFFF;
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

// TODO: see if these functions can be declared as static

function automatic void DoBranch();
begin
    $display("Branch to %0d, branch offset: %0d",pc + b_imm, b_imm);
    pc <= pc + b_imm;
    CheckIsFourByteAligned(pc);
end
endfunction


function automatic void CheckIsFourByteAligned(reg [31:0] addr);
begin
    if ((addr & 3) != 0) begin
        // TODO: raise addr not aligned exception unless 16 bit insn are enabled
    end
end
endfunction


endmodule
