package Atomic;
`include "Defines.v"

function automatic void HandleAtomic(
    const ref logic [2:0] func3,
    ref reg [7:0] DataSize,
    const ref logic [4:0] func5,
    ref reg [`REGLEN : 0] eff_addr,
    const ref logic [`REGLEN : 0] rs1_v,
    const ref logic [`REGLEN : 0] rs2_v,
    ref reg do_load,
    ref reg do_store,
    ref reg [`REGLEN : 0] write_value,
    ref reg write_to_rd,
    ref reg [`REGLEN : 0] out_val,
    ref reg[`REGLEN : 0] reseravtion_set,
    ref reg res_set_valid,
    ref reg FailedSC
);
    if(func3 == `ATOMIC_WIDE || func3 == `ATOMIC_DOUBLE)
        HandleAtomic2(DataSize, func5, eff_addr, rs1_v, rs2_v, do_load, do_store, write_value, write_to_rd, out_val, reseravtion_set, res_set_valid, FailedSC, func3 == `ATOMIC_WIDE);
    else begin
        // TODO: error
    end
endfunction

task automatic HandleAtomic2(
    ref reg [7:0] DataSize,
    const ref logic [4:0] func5,
    ref reg [`REGLEN : 0] eff_addr,
    const ref logic [`REGLEN : 0] rs1_v,
    const ref logic [`REGLEN : 0] rs2_v,
    ref reg do_load,
    ref reg do_store,
    ref reg [`REGLEN : 0] write_value,
    ref reg write_to_rd,
    ref reg [`REGLEN : 0] out_val,
    ref reg[`REGLEN : 0] reseravtion_set,
    ref reg res_set_valid,
    ref reg FailedSC,
    input logic is_wide
);
    unique case(func5)
    `LOAD_RESERVED: begin
        DataSize <= is_wide ? 32 : 64;
        eff_addr <= rs1_v;
        do_load <= 1;
        res_set_valid <= 1;
        reseravtion_set <= rs1_v;
        write_to_rd <= 1;
    end
    `STORE_CONDITIONAL: begin
        if(res_set_valid && reseravtion_set == rs1_v) begin
            do_store <= 1;
            DataSize <= is_wide ? 32 : 64;
            eff_addr <= rs1_v;
            write_value <= rs2_v;
            out_val <= 0;
        end else begin
            out_val <= 1;
            FailedSC <= 1;
        end
        write_to_rd <= 1;
        res_set_valid <= 0;
    end
    default: HandleAMO(DataSize, eff_addr, do_load, rs1_v, is_wide);
    endcase

endtask

task automatic HandleAMO(ref reg [7:0] DataSize, ref reg [`REGLEN : 0] eff_addr, ref reg do_load, const ref logic [`REGLEN : 0] rs1_v, input logic is_wide);
    // TODO: check if func5 is actually a valid AMO opcode
    DataSize <= is_wide ? 32 : 64;
    eff_addr <= rs1_v;
    do_load <= 1;
endtask

task automatic HandleAtomicFinish(
    const ref logic [2:0] func3,
    ref reg [`REGLEN : 0] out_val,
    const ref logic [`REGLEN : 0] read_value,
    const ref logic [4:0] func5,
    const ref logic [`REGLEN : 0] rs1_v,
    const ref logic [`REGLEN : 0] rs2_v,
    ref reg [`REGLEN : 0] write_value,
    ref reg do_store,
    ref reg [7:0] DataSize,
    ref reg [`REGLEN : 0] eff_addr,
    ref reg write_to_rd
);
    unique case(func5)
    `LOAD_RESERVED: out_val <= { {32{read_value[31]}}, read_value[31:0] };
    `STORE_CONDITIONAL: begin end
    default: HandleAMOFinish(func5, read_value, rs1_v, rs2_v, func3 == `ATOMIC_WIDE, out_val, write_value, do_store, DataSize, eff_addr, write_to_rd);
    endcase
endtask

task automatic HandleAMOFinish(
    const ref logic [4:0] func5,
    const ref logic [`REGLEN : 0] read_value,
    const ref logic [`REGLEN : 0] rs1_v,
    const ref logic [`REGLEN : 0] rs2_v,
    input logic is_wide,
    ref reg [`REGLEN : 0] out_val,
    ref reg [`REGLEN : 0] write_value,
    ref reg do_store,
    ref reg [7:0] DataSize,
    ref reg [`REGLEN : 0] eff_addr,
    ref reg write_to_rd,
);
reg [63:0] v1;
reg [63:0] v2;
v1 = is_wide ? `EXT_32(read_value) : read_value;
v2 = is_wide ? `EXT_32(rs2_v) : rs2_v;
DataSize <= is_wide ? 32 : 64;
eff_addr <= rs1_v;
do_store <= 1;
out_val <= v1;
write_to_rd <= 1;
    unique case (func5)
    `AMOSWAP: begin write_value <= v2; end
    `AMOADD: write_value <= v1 + v2;
    `AMOAND: write_value <= v1 & v2;
    `AMOOR: write_value <= v1 | v2;
    `AMOXOR: write_value <= v1 ^ v2;
    `AMOMAX: write_value <= $signed(v1) > $signed(v2) ? v1 : v2;
    `AMOMAXU: write_value <= $unsigned(v1) > $unsigned(v2) ? v1 : v2;
    `AMOMIN: write_value <= $signed(v1) < $signed(v2) ? v1 : v2;
    `AMOMINU: write_value <= $unsigned(v1) < $unsigned(v2) ? v1 : v2;
    //TODO: use one comparator insted of 4
    endcase

endtask

endpackage
