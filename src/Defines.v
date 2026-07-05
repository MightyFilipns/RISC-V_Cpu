`ifndef DEFINES_GUARD
`define DEFINES_GUARD

`define LUI 'b0110111
`define AUIPC 'b0010111
`define JAL 'b1101111
`define JALR 'b1100111
`define BRANCH 'b1100011
`define LOAD 'b0000011
`define STORE 'b0100011
`define REG_IMM 'b0010011
`define REG_REG 'b0110011
`define MISC_MEM 'b0001111
`define SYSTEM 'b1110011

`define ATOMIC 'b0101111

`define LOAD_FP   'b0000111
`define STORE_FP  'b0100111
`define OP_FP     'b1010011
`define FMADD     'b1000011
`define FMSUB     'b1000111
`define FNMSUB    'b1001011
`define FNMADD    'b1001111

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

// Funct7 for I extension
`define I_EXT 0
// Funct3 for REG-IMM/REG-REG insns

`define ADD_SUB 'b000
`define SLT 'b010
`define SLTU 'b011
`define XOR 'b100
`define OR 'b110
`define AND 'b111
`define SLL 'b001
`define SRL_SRA 'b101

// Funct3 for Zifenci
`define FENCE_I 'b001

// F3 for SYSTEM major opcode
`define ECALL_EBREAK 'b0
`define HYPERVISOR_SYSTEM 'b100
`define CSRRW 'b001
`define CSRRS 'b010
`define CSRRC 'b011
`define CSRRWI 'b101
`define CSRRSI 'b110
`define CSRRCI 'b111

// F12 for SYSTEM major opcode
`define ECALL 0
`define EBREAK 1
`define SRET 'b0001000_00010
`define MRET 'b0011000_00010
`define MNRET 'b0111000_00010
`define WFI 'b0001000_00101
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

`endif
