`ifndef DEFINES_GUARD
`define DEFINES_GUARD

`define LUI 7'b0110111
`define AUIPC 7'b0010111
`define JAL 7'b1101111
`define JALR 7'b1100111
`define BRANCH 7'b1100011
`define LOAD 7'b0000011
`define STORE 7'b0100011
`define REG_IMM 7'b0010011
`define REG_REG 7'b0110011
`define MISC_MEM 7'b0001111
`define SYSTEM 7'b1110011

`define ATOMIC 7'b0101111

`define LOAD_FP   7'b0000111
`define STORE_FP  7'b0100111
`define OP_FP     7'b1010011
`define FMADD     7'b1000011
`define FMSUB     7'b1000111
`define FNMSUB    7'b1001011
`define FNMADD    7'b1001111

// 64-bit
`define WIDE_IMM_REG 7'b0011011
`define WIDE_REG_REG 7'b0111011


// Funct3 for branch functions
`define BEQ 3'b000
`define BNE 3'b001
`define BLT 3'b100
`define BGE 3'b101
`define BLTU 3'b110
`define BGEU 3'b111

// Funct3 for load insn
`define LB 3'b000
`define LH 3'b001
`define LW 3'b010
`define LBU 3'b100
`define LHU 3'b101
`define LWU 3'b110 // 64-bit
`define LD 3'b011 // 64-bit

// Funct3 for store insn
`define SB 3'b000
`define SH 3'b001
`define SW 3'b010
`define SD 3'b011 // 64-bit

// Funct7 for I extension
`define I_EXT 0
// Funct3 for REG-IMM/REG-REG insns

`define ADD_SUB 3'b000
`define SLT 3'b010
`define SLTU 3'b011
`define XOR 3'b100
`define OR 3'b110
`define AND 3'b111
`define SLL 3'b001
`define SRL_SRA 3'b101

// Funct3 for Zifenci
`define FENCE_I 3'b001

// F3 for SYSTEM major opcode
`define ECALL_EBREAK 3'b000
`define HYPERVISOR_SYSTEM 3'b100
`define CSRRW 3'b001
`define CSRRS 3'b010
`define CSRRC 3'b011
`define CSRRWI 3'b101
`define CSRRSI 3'b110
`define CSRRCI 3'b111

// F12 for SYSTEM major opcode
`define ECALL 12'b0
`define EBREAK 12'b1
`define SRET 12'b0001000_00010
`define MRET 12'b0011000_00010
`define MNRET 12'b0111000_00010
`define WFI 12'b0001000_00101
`define SFENCE_VMA 12'b0001001?????
// Funct7 for M extension
`define M_EXT 'b1
// Funct3 for M extension
`define MUL 'b000
`define MULH 'b001
`define MULHSU 'b010
`define MULHU 'b011
`define DIV 'b100
`define DIVU 'b101
`define REM 'b110
`define REMU 'b111

// Funct3 for A extension
`define ATOMIC_WIDE 'b010
`define ATOMIC_DOUBLE 'b011

// Funct7 for A extension
`define LOAD_RESERVED 'b00010
`define STORE_CONDITIONAL 'b00011
`define AMOSWAP 'b0001
`define AMOADD 'b00000
`define AMOXOR 'b00100
`define AMOAND 'b01100
`define AMOOR 'b01000
`define AMOMIN 'b10000
`define AMOMAX 'b10100
`define AMOMINU 'b11000
`define AMOMAXU 'b11100

// CSRs 
`define CSR_MSTATUS 'h300

// FP CSRs
`define CSR_FFLAGS 'h1
`define CSR_FRM 'h2
`define CSR_FCSR 'h3

// Funct7 For F extension
`define FADDS 0
`define FSUBS 'b100
`define FMULS 'b1000
`define FDIVS 'b1100
`define FSQRTS 'b0101100
`define F_SIGN_INJ_S 'b10000
`define FMIN_MAXS 'b10100
`define FCVT_WS 'b1100000
`define FMV_XW_FCLASS_S 'b1110000
`define FCMP 'b1010000
`define FCVT_SW 'b1101000
`define FMV_WX 'b1111000

// Funct3 for F extension
// Sign injection insns
`define SI_NORMAL 0
`define SI_NEGATE 1
`define SI_XOR 2

// Min Max
`define FMIN 0
`define FMAX 1

// Int -> FP
`define FCVT_SIGNED 0
`define FCVT_UNSIGNED 1

// Comparsion FP
`define FP_EQUAL 'b010
`define FP_LESS_THAN 1
`define FP_LESS_OR_EQUAL 0

// Misc FP
`define FMVXW 0
`define FCLASS_S 1

// 64F
`define FCVT_S_L // INT64 -> FP
`define FCVT_L_S // FP -> IN64

// Rounding modes
`define RM_TO_NEAREST_EVEN 0
`define RM_TOWARDS_ZERO 1
`define RM_ROUND_DOWN 'b010
`define RM_ROUND_UP 'b011
`define RM_TO_NEAREST_MAX_MAG 'b100

// Misc
`define FP_ARG reg [BIT_WIDTH - 1 : 0]
`define FP_ARG_WIRE wire [BIT_WIDTH - 1 : 0]
`define FP_ROUNDING_MODE_SIZE [2 : 0]

`define XLEN 64
`define REGLEN `XLEN - 1

// FP flags indexes
`define FP_FLG_NX 0
`define FP_FLG_UF 1
`define FP_FLG_OF 2
`define FP_FLG_DZ 3
`define FP_FLG_NV 4

`define EXT_32(val) {{32{val[31]}}, val[31:0]}
`define SIM_STOP (`ifdef SYNTHESIS begin end `endif `ifndef SYNTHESIS $stop `endif)

`define USER 0
`define SUPERVISOR 1
`define HYPERVISOR 2
`define MACHINE 3

`define COMPRESSED_INSN1 00

`define CINSN(arg1, arg2) {3'b``arg1, 11'b???????????, 2'b``arg2}

// ---- Quadrant 2: SP-relative loads/stores ----
`define C_LWSP  `CINSN(010,10)
`define C_LDSP  `CINSN(011,10)
`define C_SWSP  `CINSN(110,10)
`define C_SDSP  `CINSN(111,10)

// ---- Quadrant 0: register loads/stores ----
`define C_LW    `CINSN(010,00)
`define C_LD    `CINSN(011,00)
`define C_SW    `CINSN(110,00)
`define C_SD    `CINSN(111,00)

// ---- Quadrant 1: control transfer ----
// NB: RV64C has no C.JAL (RV32-only); that funct3/op is C.ADDIW here.
`define C_J     `CINSN(101,01)
`define C_BEQZ  `CINSN(110,01)
`define C_BNEZ  `CINSN(111,01)

// ---- Quadrant 1: immediates ----
`define C_LI         `CINSN(010,01)
`define C_LUI        `CINSN(011,01)                    // rd!=x0,x2 (rd=x2 is C_ADDI16SP below)
`define C_ADDI       `CINSN(000,01)
`define C_ADDIW      `CINSN(001,01)                    // RV64 only, rd != x0
`define C_ADDI16SP   {3'b011, 11'b?00010?????, 2'b01}
`define C_ADDI4SPN   `CINSN(000,00)
`define C_NOP        16'b000_0_00000_00000_01           // exact: C.ADDI with rd=x0, imm=0

// ---- Quadrant 1: shift/andi group (funct3=100, op=01, disambiguated by [11:10]) ----
`define C_SRLI  {3'b100, 1'b?, 2'b00, 3'b???, 5'b?????, 2'b01}
`define C_SRAI  {3'b100, 1'b?, 2'b01, 3'b???, 5'b?????, 2'b01}
`define C_ANDI  {3'b100, 1'b?, 2'b10, 3'b???, 5'b?????, 2'b01}

// ---- Quadrant 1: reg-reg ALU group (funct3=100, op=01, [11:10]=11, disambiguated by bit12+[6:5]) ----
`define C_SUB   {3'b100, 1'b0, 2'b11, 3'b???, 2'b00, 3'b???, 2'b01}
`define C_XOR   {3'b100, 1'b0, 2'b11, 3'b???, 2'b01, 3'b???, 2'b01}
`define C_OR    {3'b100, 1'b0, 2'b11, 3'b???, 2'b10, 3'b???, 2'b01}
`define C_AND   {3'b100, 1'b0, 2'b11, 3'b???, 2'b11, 3'b???, 2'b01}
`define C_SUBW  {3'b100, 1'b1, 2'b11, 3'b???, 2'b00, 3'b???, 2'b01}   // RV64 only
`define C_ADDW  {3'b100, 1'b1, 2'b11, 3'b???, 2'b01, 3'b???, 2'b01}   // RV64 only

// ---- Quadrant 2: shift-left-logical immediate ----
`define C_SLLI  `CINSN(000,10)

// ---- Quadrant 2: jump/mv/add/ebreak group (funct3=100, op=10, disambiguated by bit12+rs2) ----
`define C_JR     {3'b100, 1'b0, 5'b?????, 5'b00000, 2'b10}   // rs1 != x0 (else illegal)
`define C_MV     {3'b100, 1'b0, 5'b?????, 5'b?????, 2'b10}   // rs2 != x0 (else it's C_JR)
`define C_JALR   {3'b100, 1'b1, 5'b?????, 5'b00000, 2'b10}   // rs1 != x0 (else C_EBREAK)
`define C_ADD    {3'b100, 1'b1, 5'b?????, 5'b?????, 2'b10}   // rs2 != x0 (else C_JALR/EBREAK)
`define C_EBREAK 16'b1001_0000_0000_0010                      // exact: 0x9002

// Immidiates
`define C_ADDI4SPN_IMM {{54{1'b0}}, current_insn[10:7], current_insn[12:11], current_insn[5], current_insn[6], 2'b00}

`define C_LW_IMM      {{56{1'b0}}, current_insn[5], current_insn[12:10], current_insn[6], 2'b00}
`define C_LD_IMM      {{56{1'b0}}, current_insn[6:5], current_insn[12:10], 3'b000}

`define C_SW_IMM      {{56{1'b0}}, current_insn[5], current_insn[12:10], current_insn[6], 2'b00}
`define C_SD_IMM      {{56{1'b0}}, current_insn[6:5], current_insn[12:10], 3'b000}


`define C_ADDI_IMM    {{58{current_insn[12]}}, current_insn[12], current_insn[6:2]}
`define C_ADDIW_IMM   {{58{current_insn[12]}}, current_insn[12], current_insn[6:2]}
`define C_LI_IMM      {{58{current_insn[12]}}, current_insn[12], current_insn[6:2]}

`define C_LUI_IMM     {{46{current_insn[12]}}, current_insn[12], current_insn[6:2], 12'b0}

`define C_ADDI16SP_IMM {{54{current_insn[12]}}, current_insn[12], current_insn[4:3], current_insn[5], current_insn[2], current_insn[6], 4'b0000}

`define C_J_IMM       {{52{current_insn[12]}}, current_insn[12], current_insn[8], current_insn[10:9], current_insn[6], current_insn[7], current_insn[2], current_insn[11], current_insn[5:3], 1'b0}

`define C_BRANCH_IMM    {{55{current_insn[12]}}, current_insn[12], current_insn[6:5], current_insn[2], current_insn[11:10], current_insn[4:3], 1'b0}

//`define C_BNEZ_IMM    {{55{current_insn[12]}}, current_insn[12], current_insn[6:5], current_insn[2], current_insn[11:10], current_insn[4:3], 1'b0}


`define C_SLLI_IMM    {{58{1'b0}}, current_insn[12], current_insn[6:2]}

`define C_LWSP_IMM    {{56{1'b0}}, current_insn[3:2], current_insn[12], current_insn[6:4], 2'b00}
`define C_LDSP_IMM    {{55{1'b0}}, current_insn[4:2], current_insn[12], current_insn[6:5], 3'b000}

`define C_SWSP_IMM    {{56{1'b0}}, current_insn[8:7], current_insn[12:9], 2'b00}
`define C_SDSP_IMM    {{55{1'b0}}, current_insn[9:7], current_insn[12:10], 3'b000}

`ifdef VERILATOR
    `define FINISH $finish
    `define UNREACHABLE begin $display("UNREACHABLE"); $finish(); end
`else
    `define FINISH
    `define UNREACHABLE begin end
`endif

`endif
