module testcpu
(
   input wire a_Clock,
   input wire [63:0] a_ReadResult,

   output reg [7:0] a_WriteSize,
   output reg [63:0] a_ToWrite,
   output reg [63:0] a_Address
);
`include "Defines.v"
// `include "ControlStatusRegisters.v"
// `include "FloatingPoint.v"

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

reg [`REGLEN:0] registers[32];
`ifndef SYNTHESIS
initial registers[2] = 2500;  // Stack pointer
initial registers[1] = 1500;  // Return pointer
initial registers[10] = 5;  // First func argument  b
initial registers[11] = 6;  // Second func argument f
`endif

reg[`REGLEN:0] u_imm;

reg[`REGLEN:0] pc = 0;
reg[`REGLEN:0] old_pc = 1;  // Intentionally to prevent pc from being incremented for the first insn

reg[`REGLEN:0] j_imm;

reg[`REGLEN:0] b_imm;

reg[`REGLEN:0] s_imm;

reg[`REGLEN:0] NewRDVal = 0;
reg write_to_rd = 0;
wire [`REGLEN:0] a_ToDecode;

reg[31:0] bit32_temp = 0;

reg ValidReservationSet = 0;
reg[`REGLEN:0] reservation_set = 0;


reg AMO_stage = 0;
reg StallEXE = 0;

assign a_ToDecode = a_ReadResult;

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
            if(StallEXE)
                StallEXE <= 0;
            else
                decode_state <= `MEM;
        end
        `MEM: begin
            DoMemory();
            decode_state <= `WB;
        end
        `WB: begin
            if (write_to_rd && (ris_rd != 0))
                registers[ris_rd] <= NewRDVal;
            decode_state <= `FETCH;
        end
    endcase
end

task DecodeInsn();
    // In this state the a_ReadResult is always the next insn
    // a_ToDecode = a_ReadResult;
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
task EXECUTE();
$display("Executing insn %0b - %0d", insn, (pc / 4) + 1);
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
        InvalidateReservationSet();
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
        // ExecuteCSR();
        // TODO: implemented when needed
    end
    `ATOMIC: begin
        ExecuteAtomic();
    end
    `OP_FP: begin
        // ExecuteFP_OP();
    end
    `LOAD_FP: begin 
        // ExecuteFP_LOAD();
    end
    `STORE_FP: begin
        // ExecuteFP_STORE();
    end
    `ifndef SYNTHESIS
    default: $finish(); // TODO: throw invalid insn exception
    `endif
endcase
endtask

task DoMemory();
    if (insn == `LOAD) begin
        write_to_rd <= 1;
        unique case (ris_funct3)
        `LB: begin
            NewRDVal[7:0] <= a_ReadResult[7:0];
            NewRDVal[63:8] <= {56{a_ReadResult[7]}};
        end
        `LH: begin
            NewRDVal[15:0] <= a_ReadResult[15:0];
            NewRDVal[63:16] <= {48{a_ReadResult[15]}};
        end
        `LW:  begin
            NewRDVal[31:0] <= a_ReadResult[31:0];
            NewRDVal[63:32] <= {32{a_ReadResult[31]}};
        end
        `LD: NewRDVal <= a_ReadResult;
        `LBU: NewRDVal <= a_ReadResult & 'h000000FF;
        `LHU: NewRDVal <= a_ReadResult & 'h0000FFFF;
        `LWU: NewRDVal <= a_ReadResult & 64'hFFFFFFFF;
        endcase
    end
    if (ValidReservationSet) begin
        write_to_rd <= 1;
        if(ris_funct3 == `ATOMIC_WIDE) begin
            NewRDVal[31:0] <= a_ReadResult[31:0];
            NewRDVal[63:32] <= {32{a_ReadResult[31]}};
        end
        else if(ris_funct3 == `ATOMIC_DOUBLE)
            NewRDVal <= a_ReadResult;
    end
endtask

task ExecuteWideRegReg();
    write_to_rd <= 1;
    unique case (ris_funct7)
        `M_EXT: ExecuteWRRMExt();
        default: ExecuteWRRBase();
    endcase
    
    NewRDVal[31:0] <= bit32_temp[31:0];
    NewRDVal[63:32] <= {32{bit32_temp[31]}};
endtask

task ExecuteWRRMExt();
    unique case (ris_funct3)
        `MUL: bit32_temp <= 0;// registers[ris_rs1][31:0] * registers[ris_rs2][31:0];
        `DIV: begin
            if (registers[ris_rs2][31:0] == 0)
            bit32_temp <= -1;
            else if (registers[ris_rs1][31:0] == 'h80_00_00_00 && registers[ris_rs2][31:0] == -1)  // Special case Overflow
                bit32_temp <= 'h80_00_00_00;
            else
            bit32_temp <= 0;// $signed(registers[ris_rs1][31:0]) / $signed(registers[ris_rs2][31:0]);
        end
        `DIVU: begin
            if (registers[ris_rs2][31:0] == 0)
                bit32_temp <= -1;
            else
                bit32_temp <= 0;// $unsigned(registers[ris_rs1][31:0]) / $unsigned(registers[ris_rs2][31:0]);
        end
        `REM: begin
            if (registers[ris_rs2][31:0] == 0)
                bit32_temp <= registers[ris_rs1][31:0];
            else if (registers[ris_rs1][31:0] == 'h80_00_00_00 && registers[ris_rs2][31:0] == -1)  // Special case Overflow
                bit32_temp <= 0;
            else
                bit32_temp <= 0;// $signed(registers[ris_rs1][31:0]) % $signed(registers[ris_rs2][31:0]);
        end
        `REMU: begin
            if (registers[ris_rs2][31:0] == 0)
                bit32_temp <= registers[ris_rs1][31:0];
            else
                bit32_temp <= 0;// $unsigned(registers[ris_rs1][31:0]) % $unsigned(registers[ris_rs2][31:0]);
        end
    endcase
endtask

// Handles Wide Reg to Reg RV64I insn
task ExecuteWRRBase();
unique case (ris_funct3)
    `ADD_SUB: begin
        bit32_temp <= i_imm[31:0] + registers[ris_rs1][31:0];
    end
    `SLL: begin
        bit32_temp <= 0; //registers[ris_rs1][31:0] << i_imm[4:0];
    end
    `SRL_SRA: begin
        if (a_ToDecode[30]) begin
            bit32_temp <= 0; //$signed(registers[ris_rs1][31:0]) >>> i_imm[4:0];
        end else begin
            bit32_temp <= 0; // registers[ris_rs1][31:0] >> i_imm[4:0];
        end
    end
    endcase
endtask



task ExecuteWideRegImm();
    write_to_rd <= 1;
    unique case (ris_funct3)
    `ADD_SUB: begin
        if (a_ToDecode[30]) begin
            bit32_temp <= registers[ris_rs1][31:0] - i_imm[31:0];
        end else begin
            bit32_temp <= registers[ris_rs1][31:0] + i_imm[31:0];
        end
    end
    `SLL: begin
        bit32_temp <= 0; // registers[ris_rs1][31:0] << registers[ris_rs2][31:0];
    end
    `SRL_SRA: begin
        if (a_ToDecode[30]) begin
            bit32_temp <= 0; // registers[ris_rs1][31:0] >>> registers[ris_rs2][31:0];
        end else begin
            bit32_temp <= 0; // registers[ris_rs1][31:0] >> registers[ris_rs2][31:0];
        end
    end
    endcase
    NewRDVal[31:0] <= bit32_temp[31:0];
    NewRDVal[63:32] <= {32{bit32_temp[31]}};
endtask

task ExecuteRegImm();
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
        NewRDVal <= 0; // registers[ris_rs1] << i_imm[5:0];
    end
    `SRL_SRA: begin
        if (a_ToDecode[30]) begin
            NewRDVal <= 0; // $signed(registers[ris_rs1]) >>> i_imm[5:0];
        end else begin
            NewRDVal <= 0; // registers[ris_rs1] >> i_imm[5:0];
        end
    end
    endcase
endtask

// function automatic void WrireRD(input reg[`REGLEN:0] NewVal);
//     NewRDVal <= NewRDVal;
//     write_to_rd <= 1;
// endfunction

task ExecuteRegReg();
    write_to_rd <= 1;
    $display("REG_REG");
    unique case (ris_funct7)
        `M_EXT: ExecuteMExtRegReg();
        default: ExecuteBaseRegReg();
    endcase
endtask

task ExecuteBaseRegReg();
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
            NewRDVal <= 0; // registers[ris_rs1] >>> registers[ris_rs2];
        end else begin
            NewRDVal <= 0; // registers[ris_rs1] >> registers[ris_rs2];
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

task ExecuteMExtRegReg();
    reg [127:0] a;
    reg [127:0] b;
    $display("M ext vals %d, %d", registers[ris_rs1], registers[ris_rs2]);
    unique case (ris_funct3)
    // `MUL: NewRDVal <= registers[ris_rs1] * registers[ris_rs2];
    `MULH: begin
        a[63:0] <= registers[ris_rs1];
        a[127:64] <= {64{registers[ris_rs1][63]}};

        b[63:0] <= registers[ris_rs2];
        b[127:64] <= {64{registers[ris_rs2][63]}};
        // NewRDVal <= {$signed(a) * $signed(b)}[127:64];
    end
    `MULHU:begin
        a[63:0] <= registers[ris_rs1];
        a[127:64] <= 0;

        b[63:0] <= registers[ris_rs2];
        b[127:64] <= 0;
        // NewRDVal <= {$unsigned(a) * $unsigned(b)}[127:64];
    end
    `MULHSU: begin
        a[63:0] <= registers[ris_rs1];
        a[127:64] <= {64{registers[ris_rs1][63]}};

        b[63:0] <= registers[ris_rs2];
        b[127:64] <= 0;
        // NewRDVal <= {$signed(a) * $unsigned(b)}[127:64];
    end
    `DIV: begin
        if (registers[ris_rs2] == 0)
            NewRDVal <= -1;
        else if (registers[ris_rs1] == 'h80_00_00_00_00_00_00_00 && registers[ris_rs2] == -1)  // Special case Overflow
            NewRDVal <= 'h80_00_00_00_00_00_00_00;
        else
            NewRDVal <= 0;// $signed(registers[ris_rs1]) / $signed(registers[ris_rs2]);
    end
    `DIVU: begin
        if (registers[ris_rs2] == 0)
            NewRDVal <= -1;
        else
            NewRDVal <= 0;// $unsigned(registers[ris_rs1]) / $unsigned(registers[ris_rs2]);
    end
    `REM: begin
        if (registers[ris_rs2] == 0)
            NewRDVal <= registers[ris_rs1];
        else if (registers[ris_rs1] == 'h80_00_00_00_00_00_00_00 && registers[ris_rs2] == -1)  // Special case Overflow
            NewRDVal <= 0;
        else
            NewRDVal <= 0;// $signed(registers[ris_rs1]) % $signed(registers[ris_rs2]);
    end
    `REMU: begin
        if (registers[ris_rs2] == 0)
            NewRDVal <= registers[ris_rs1];
        else
            NewRDVal <= 0;// $unsigned(registers[ris_rs1]) % $unsigned(registers[ris_rs2]);
        end
    endcase
endtask


task ExecuteBranch();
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

/*
task automatic ExecuteCSR();
    reg [11:0] SRC_DST_CSR;
    reg [`REGLEN:0] rs1_extened = 0;
    reg [`REGLEN:0] rs1_extened_inverted = 0;
    reg[`REGLEN:0] temp;

    rs1_extened[4:0] = ris_rs1;
    rs1_extened_inverted[4:0] = ~ris_rs1;
    SRC_DST_CSR = a_ToDecode[31:20];
    unique case (ris_funct3)
        `CSRRW: begin
            if (ris_rd != 0) begin
                write_to_rd <= 1;
                NewRDVal <= temp;
                ReadCSR(SRC_DST_CSR, temp);
                WriteCSR(SRC_DST_CSR, registers[ris_rs1]);
            end else
                WriteCSR(SRC_DST_CSR, registers[ris_rs1]);
        end
        `CSRRS: begin
            write_to_rd <= 1;
            NewRDVal <= temp;
            ReadCSR(SRC_DST_CSR, temp);
            if(registers[ris_rs1] != 0)
                WriteCSR(SRC_DST_CSR, registers[ris_rs1] | temp);
        end
        `CSRRC: begin
            write_to_rd <= 1;
            NewRDVal <= temp;
            ReadCSR(SRC_DST_CSR, temp);
            if(registers[ris_rs1] != 0)
                WriteCSR(SRC_DST_CSR, (~registers[ris_rs1]) | temp);
        end
        `CSRRWI: begin
            if (ris_rd != 0) begin
                write_to_rd <= 1;
                NewRDVal <= temp;
                ReadCSR(SRC_DST_CSR, temp);
                WriteCSR(SRC_DST_CSR, rs1_extened);
            end else
                WriteCSR(SRC_DST_CSR, rs1_extened);
        end
        `CSRRSI: begin
            write_to_rd <= 1;
            NewRDVal <= temp;
            ReadCSR(SRC_DST_CSR, temp);
            if(ris_rs1 != 0)
                WriteCSR(SRC_DST_CSR, rs1_extened | temp);
        end
        `CSRRCI: begin
            write_to_rd <= 1;
            NewRDVal <= temp;
            ReadCSR(SRC_DST_CSR, temp);
            if(ris_rs1 != 0)
                WriteCSR(SRC_DST_CSR, rs1_extened_inverted | temp);
        end
    endcase
endtask
*/

task ExecuteAtomic(); 
    reg AQ;
    reg RL;
    
    AQ = a_ToDecode[26];
    RL = a_ToDecode[25];

    if (ris_funct3 == `ATOMIC_WIDE) begin
        case(a_ToDecode[31:27])
        `LOAD_RESERVED: begin
            a_WriteSize <= 0;
            a_Address <= registers[ris_rs1];
            ValidReservationSet <= 1;
            reservation_set <= registers[ris_rs1];
            CheckIsFourByteAligned(registers[ris_rs1]);
        end
        `STORE_CONDITIONAL: begin
            write_to_rd <= 1;
            if(ValidReservationSet && reservation_set == registers[ris_rs1]) begin
                a_WriteSize <= 32;
                a_Address <= reservation_set;
                a_ToWrite <= registers[ris_rs2];
                NewRDVal <= 0;
            end else begin
                NewRDVal <= 1;
            end
            InvalidateReservationSet();
        end
        default: ExecuteZAMMO_WIDE();
        endcase
    end else if (ris_funct7 == `ATOMIC_DOUBLE) begin
        case(a_ToDecode[31:27])
        `LOAD_RESERVED: begin
            a_WriteSize <= 0;
            a_Address <= registers[ris_rs1];
            ValidReservationSet <= 1;
            reservation_set <= registers[ris_rs1];
            CheckIsFourByteAligned(registers[ris_rs1]);
        end
        `STORE_CONDITIONAL: begin
            write_to_rd <= 1;
            if(ValidReservationSet && reservation_set == registers[ris_rs1]) begin
                a_WriteSize <= 64;
                a_Address <= reservation_set;
                a_ToWrite <= registers[ris_rs2];
                NewRDVal <= 0;
            end else begin
                NewRDVal <= 1;
            end
            InvalidateReservationSet();
        end
        default: ExecuteZAMMO_DOUBLE(); 
        endcase
    end else begin
        // TODO: report error
    end
         
endtask

`define SET_WRITE32(val) begin end // begin a_ToWrite[31:0] <= val[31:0];  a_ToWrite[63:32] <= {32{val[31]}}; end

task ExecuteZAMMO_WIDE();
if (AMO_stage == 0) begin
    a_WriteSize <= 0;
    a_Address <= registers[ris_rs1];
    AMO_stage <= 1;
    StallEXE <= 0;
end else begin
    write_to_rd <= 1;
    NewRDVal <= a_ReadResult;
    a_WriteSize <= 32;
    case(a_ToDecode[31:27])
        `AMOSWAP:
            `SET_WRITE32(registers[ris_rs2])
        `AMOADD:
            `SET_WRITE32({registers[ris_rs2] + a_ReadResult})
        `AMOAND:
            `SET_WRITE32({registers[ris_rs2] & a_ReadResult})
        `AMOOR:
            `SET_WRITE32({registers[ris_rs2] | a_ReadResult})
        `AMOXOR:
            `SET_WRITE32({registers[ris_rs2] ^ a_ReadResult})
        `AMOMAX: 
            if($signed(registers[ris_rs2]) > $signed(a_ReadResult))
                `SET_WRITE32(registers[ris_rs2])
            else
                `SET_WRITE32(a_ReadResult)
        `AMOMAXU:
            if($unsigned(registers[ris_rs2]) > $unsigned(a_ReadResult))
                `SET_WRITE32(registers[ris_rs2])
            else
                `SET_WRITE32(a_ReadResult)
        `AMOMIN:
            if($signed(registers[ris_rs2]) < $signed(a_ReadResult))
                `SET_WRITE32(registers[ris_rs2])
            else
                `SET_WRITE32(a_ReadResult)
        `AMOMINU:
            if($unsigned(registers[ris_rs2]) < $unsigned(a_ReadResult))
                `SET_WRITE32(registers[ris_rs2])
            else
                `SET_WRITE32(a_ReadResult)
    endcase
    AMO_stage <= 0;
end
endtask

`define SET_WRITE64(val) a_ToWrite <= val;

task ExecuteZAMMO_DOUBLE();
if (AMO_stage == 0) begin
    a_WriteSize <= 0;
    a_Address <= registers[ris_rs1];
    AMO_stage <= 1;
    StallEXE <= 0;
end else begin
    write_to_rd <= 1;
    NewRDVal <= a_ReadResult;
    a_WriteSize <= 64;
    case(a_ToDecode[31:27])
        `AMOSWAP: 
            `SET_WRITE64(registers[ris_rs2])
        `AMOADD:
            `SET_WRITE64({registers[ris_rs2] + a_ReadResult})
        `AMOAND:
            `SET_WRITE64({registers[ris_rs2] & a_ReadResult})
        `AMOOR:
            `SET_WRITE64({registers[ris_rs2] | a_ReadResult})
        `AMOXOR:
            `SET_WRITE64({registers[ris_rs2] ^ a_ReadResult})
        `AMOMAX: 
            if($signed(registers[ris_rs2]) > $signed(a_ReadResult))
                `SET_WRITE64(registers[ris_rs2])
            else
                `SET_WRITE64(a_ReadResult)
        `AMOMAXU:
            if($unsigned(registers[ris_rs2]) > $unsigned(a_ReadResult))
                `SET_WRITE64(registers[ris_rs2])
            else
                `SET_WRITE64(a_ReadResult)
        `AMOMIN:
            if($signed(registers[ris_rs2]) < $signed(a_ReadResult))
                `SET_WRITE64(registers[ris_rs2])
            else
                `SET_WRITE64(a_ReadResult)
        `AMOMINU:
            if($unsigned(registers[ris_rs2]) < $unsigned(a_ReadResult))
                `SET_WRITE64(registers[ris_rs2])
            else
                `SET_WRITE64(a_ReadResult)
    endcase
    AMO_stage <= 0;
end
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

function void InvalidateReservationSet();
    ValidReservationSet <= 0;
    reservation_set <= 0;
endfunction


endmodule
