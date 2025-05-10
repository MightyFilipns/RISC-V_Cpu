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

// Funct3 for Zifenci
`define FENCE_I 'b001

// Funct3 for CSRs
`define CSRRW 'b001
`define CSRRS 'b010
`define CSRRC 'b011
`define CSRRWI 'b101
`define CSRRSI 'b110
`define CSRRCI 'b111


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
