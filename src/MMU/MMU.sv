module MMU(clock, current_insn, rs1_v, rs2_v, do_load, do_store, eff_addr, read_value, DataSize, write_value, reset, load_done, out_val, done, write_to_rd, illegal_insn, clear_illegal, store_done);
`ifdef VERILATOR
    `include "Defines.v"
`else
    `include "../Defines.v"
`endif

input wire clock;
input wire [31 : 0] current_insn;
input wire [`REGLEN : 0] rs1_v;
input wire [`REGLEN : 0] rs2_v;
output reg [`REGLEN : 0] out_val;
input wire [`REGLEN : 0] read_value;
output reg [`REGLEN : 0] eff_addr;
output reg do_load;
output reg [7:0] DataSize;
input wire reset;
output reg done;
output reg do_store;
output reg [`REGLEN : 0] write_value;
input wire load_done;
output reg write_to_rd;
output reg illegal_insn;
input wire clear_illegal;
input wire store_done;
//import Atomic::*;

initial do_store = 0;
initial out_val = 0;
initial eff_addr = 0;
initial do_load = 0;
initial DataSize = 0;
initial done = 0;
initial write_value = 0;
initial write_to_rd = 0;
initial illegal_insn = 0;

reg [63:0] i_imm = 0;//{{52{current_insn[31]}}, current_insn[31:20] };
reg [63:0] s_imm = 0;//{{52{current_insn[31]}}, current_insn[31:25],  current_insn[11:7]};

reg [2:0] func3 = 0; //current_insn[14:12];
reg [4:0] func5 = 0; //current_insn[31:27];

reg[`REGLEN : 0] reseravtion_set;
reg res_set_valid;
reg FailedSC;

typedef enum bit[2:0]
{
    Idle,
    SetDataSize,
    WaitForMem
} MMU_state_e;

MMU_state_e state = Idle;

reg [6:0] curr_insn = 0;

reg is_valid = 0;
reg is_wide = 0;
reg res_set_valid_equals = 0;
reg [63:0] v2;
reg [63:0] v1;
reg [3:0] comp_val;

typedef enum bit[2:0]
{
    Atomic_idle,
    Atomic_st1,
    AtomicWait1,
    Atomic_st2,
    AtomicStoreDoneWait
} Atomic_state_e;

Atomic_state_e atc_state = Atomic_idle;

always @(posedge clock) begin
    if(done) begin
        done <= 0;
        do_load <= 0;
        do_store <= 0;
        DataSize <= 0;
    end

    if(reset) begin
        state <= SetDataSize;
        curr_insn <= current_insn[6:0];
        func3 <= current_insn[14:12];
        func5 <= current_insn[31:27];
        i_imm <= {{52{current_insn[31]}}, current_insn[31:20] };
        s_imm <= {{52{current_insn[31]}}, current_insn[31:25],  current_insn[11:7]};

        is_valid <= (current_insn[14:12] == `ATOMIC_WIDE) || (current_insn[14:12] == `ATOMIC_DOUBLE);
        is_wide <= current_insn[14:12] == `ATOMIC_WIDE;
        v2 <= (current_insn[14:12] == `ATOMIC_WIDE) ? `EXT_32(rs2_v) : rs2_v;
        res_set_valid_equals <= res_set_valid && reseravtion_set == rs1_v;
    end
    if(clear_illegal) begin
        illegal_insn <= 0;
        DataSize <= 0;
        do_load <= 0;
        do_store <= 0;
        state <= Idle;
        atc_state <= Atomic_idle;
    end
    else begin
        unique case(state)
            Idle: begin end
            SetDataSize: HandleDataSize();
            WaitForMem: WaitMem();
            default: `UNREACHABLE
        endcase
    end
end

task WaitMem();
    if (load_done) begin
        unique casez (curr_insn)
            `LOAD: HandleLoadFinish();
            `ATOMIC: begin
                atc_state <= Atomic_st1;
                v1 <= is_wide ? `EXT_32(read_value) : read_value;
                do_load <= 0; // Needs to be set earlier because of IOMMU bugs
            end
            default: begin
                
            end
        endcase
        /*if(curr_insn[1:0] != 2'b11) begin
            casez (current_insn[15:0])
                `C_LWSP: out_val <= { {32{read_value[31]}},  read_value[31:0]  };
                `C_LDSP: out_val <= read_value;
                `C_LW: out_val <= { {32{read_value[31]}},  read_value[31:0]  };
                `C_LD: out_val <= read_value;
                default: begin end
            endcase
            done <= 1;
            state <= Idle;
        end*/
    end

    unique case(atc_state)
        Atomic_st1: begin
            comp_val[0] <= $signed(v1) > $signed(v2);
            comp_val[1] <= $unsigned(v1) > $unsigned(v2);
            comp_val[2] <= $signed(v2) > $signed(v1);
            comp_val[3] <= $unsigned(v2) > $unsigned(v1);
            atc_state <= AtomicWait1;
        end
        AtomicWait1: begin
            atc_state <= Atomic_st2;
        end
        Atomic_st2: begin
            HandleAtomicFinish();
            atc_state <= AtomicStoreDoneWait;
        end
        AtomicStoreDoneWait: begin
            if(store_done || func5 == `LOAD_RESERVED) begin
                done <= 1;
                state <= Idle;
                atc_state <= Atomic_idle;
            end
        end
        Atomic_idle: begin end
        default: `UNREACHABLE
    endcase

    if ((do_store && store_done) || FailedSC) begin
        done <= 1;
        state <= Idle;
        FailedSC <= 0;
    end
endtask

function void HandleLoadFinish();
    unique case (func3)
        `LB: out_val <= { {56{read_value[7]}},  read_value[7:0]  };
        `LH: out_val <= { {48{read_value[15]}}, read_value[15:0] };
        `LW: out_val <= { {32{read_value[31]}}, read_value[31:0] };
        `LD: out_val <= read_value;
        `LBU: out_val <= read_value & 'h000000FF;
        `LHU: out_val <= read_value & 'h0000FFFF;
        `LWU: out_val <= read_value & 64'hFFFFFFFF;
        default: begin end // TODO: exception
    endcase
    done <= 1;
    state <= Idle;
endfunction

task HandleDataSize();
    state <= WaitForMem;
    unique case(curr_insn)
    `LOAD: HandleLoad();
    `STORE: HandleStore();
    `MISC_MEM: HandleFENCE();
    `ATOMIC: HandleAtomic();
    default: begin
        unique casez (current_insn[15:0])
            /*`C_LWSP: begin
                DataSize <= 32;
                eff_addr <= rs1_v + `C_LWSP_IMM ;
                write_to_rd <= 1;
                do_load <= 1;
            end
            `C_LDSP: begin
                DataSize <= 64;
                eff_addr <= rs1_v + `C_LDSP_IMM;
                write_to_rd <= 1;
                do_load <= 1;
            end
            `C_SWSP: begin
                DataSize <= 32;
                eff_addr <= rs1_v + `C_SWSP_IMM;
                write_value <= rs2_v;
                do_store <= 1;
                write_to_rd <= 0;
            end
            `C_SDSP: begin
                DataSize <= 64;
                eff_addr <= rs1_v + `C_SDSP_IMM;
                write_value <= rs2_v;
                do_store <= 1;
                write_to_rd <= 0;
            end
            `C_LW: begin
                DataSize <= 32;
                eff_addr <= `C_LW_IMM  + rs1_v;
                write_to_rd <= 1;
                do_load <= 1;
            end
            `C_LD: begin
                DataSize <= 64;
                eff_addr <= `C_LD_IMM + rs1_v;
                write_to_rd <= 1;
                do_load <= 1;
            end
            `C_SW: begin
                DataSize <= 32;
                eff_addr <= `C_SW_IMM + rs1_v;
                write_value <= rs2_v;
                do_store <= 1;
                write_to_rd <= 0;
            end
            `C_SD: begin
                DataSize <= 64;
                eff_addr <= `C_SD_IMM + rs1_v;
                write_value <= rs2_v;
                do_store <= 1;
                write_to_rd <= 0;
            end*/
            default: begin state <= Idle; illegal_insn <= 1; end
        endcase
    end
    endcase
endtask

function void HandleFENCE();
// NOP for now
    done <= 1;
    state <= Idle;
endfunction

// TODO: properly check for invalid funct3
function void HandleLoad();
    do_load <= 1;
    eff_addr <= rs1_v + i_imm;
    unique case(func3)
    `LB: DataSize <= 8;
    `LBU: DataSize <= 8;
    `LH: DataSize <= 16;
    `LHU: DataSize <= 16;
    `LW: DataSize <= 32;
    `LWU: DataSize <= 32;
    `LD: DataSize <= 64;
    default: begin $display("Invalid funct3"); DataSize <= 0; do_load <= 0; end // TODO: exception
    endcase
    write_to_rd <= 1;
endfunction

function void HandleStore();
    eff_addr <= rs1_v + s_imm;
    unique case(func3)
    `SB: DataSize <= 8;
    `SH: DataSize <= 16;
    `SW: DataSize <= 32;
    `SD: DataSize <= 64;
    default: begin $display("Invalid funct3"); DataSize <= 0; do_load <= 0; end // TODO: exception
    endcase
    write_value <= rs2_v;
    do_store <= 1;
    write_to_rd <= 0;
endfunction

task automatic HandleAtomic();
    if(is_valid)
        HandleAtomic2();
    else begin
        // TODO: error
    end
endtask

task automatic HandleAtomic2();
    unique case(func5)
    `LOAD_RESERVED: begin
        do_load <= 1;
        res_set_valid <= 1;
        reseravtion_set <= rs1_v;
        write_to_rd <= 1;
    end
    `STORE_CONDITIONAL: begin
        if(res_set_valid_equals) begin
            do_store <= 1;
            write_value <= rs2_v;
            out_val <= 0;
        end else begin
            out_val <= 1;
            FailedSC <= 1;
        end
        write_to_rd <= 1;
        res_set_valid <= 0;
    end
    default: HandleAMO();
    endcase

    DataSize <= is_wide ? 32 : 64;
    eff_addr <= rs1_v;
endtask

task automatic HandleAMO();
    // TODO: check if func5 is actually a valid AMO opcode
    do_load <= 1;
endtask

task automatic HandleAtomicFinish();
    unique case(func5)
    `LOAD_RESERVED: out_val <= is_wide ? {{32{read_value[31]}}, read_value[31:0] } : read_value;
    `STORE_CONDITIONAL: begin end
    default: HandleAMOFinish();
    endcase
endtask

task automatic HandleAMOFinish();
DataSize <= is_wide ? 32 : 64;
eff_addr <= rs1_v;
do_store <= 1;
out_val <= v1;
write_to_rd <= 1;
    unique case (func5)
    `AMOSWAP: begin write_value <= v2; end
    `AMOADD: write_value <= v1 + v2; // TODO: proper WIDE sign extension
    `AMOAND: write_value <= v1 & v2;
    `AMOOR: write_value <= v1 | v2;
    `AMOXOR: write_value <= v1 ^ v2;


    `AMOMAX: write_value <= comp_val[0] ? v1 : v2;
    `AMOMAXU: write_value <= comp_val[1] ? v1 : v2;
    `AMOMIN: write_value <= comp_val[2] ? v1 : v2;
    `AMOMINU: write_value <= comp_val[3] ? v1 : v2;
    default: begin end // TODO: exception
    endcase

endtask


endmodule
