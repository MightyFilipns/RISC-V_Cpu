package Atomic;
`include "Defines.v"


/*
task automatic PreCalc(input [2:0] func3, input [`REGLEN : 0] rs2_v);

endtask*/


task automatic HandleAtomic(
    input [2:0] func3,
    ref reg [7:0] DataSize,
    input [4:0] func5,
    ref reg [`REGLEN : 0] eff_addr,
    input [`REGLEN : 0] rs1_v,
    input [`REGLEN : 0] rs2_v,
    ref reg do_load,
    ref reg do_store,
    ref reg [`REGLEN : 0] write_value,
    ref reg write_to_rd,
    ref reg [`REGLEN : 0] out_val,
    ref reg[`REGLEN : 0] reseravtion_set,
    ref reg res_set_valid,
    ref reg FailedSC,
    input logic is_valid,
    input logic is_wide,
    input logic rest_set_valid_equals
);
    if(is_valid)
        HandleAtomic2(DataSize, func5, eff_addr, rs1_v, rs2_v, do_load, do_store, write_value, write_to_rd, out_val, reseravtion_set, res_set_valid, FailedSC, is_wide, rest_set_valid_equals);
    else begin
        // TODO: error
    end
endtask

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
    input logic is_wide,
    input logic res_set_valid_equals
);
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
    default: HandleAMO(DataSize, eff_addr, do_load, rs1_v, is_wide);
    endcase

    DataSize <= is_wide ? 32 : 64;
    eff_addr <= rs1_v;
endtask

task automatic HandleAMO(ref reg [7:0] DataSize, ref reg [`REGLEN : 0] eff_addr, ref reg do_load, const ref logic [`REGLEN : 0] rs1_v, input logic is_wide);
    // TODO: check if func5 is actually a valid AMO opcode
    do_load <= 1;
endtask

task automatic HandleAtomicFinish(
    input [2:0] func3,
    ref reg [`REGLEN : 0] out_val,
    input [`REGLEN : 0] read_value,
    input [4:0] func5,
    input [`REGLEN : 0] rs1_v,
    input [`REGLEN : 0] rs2_v,
    ref reg [`REGLEN : 0] write_value,
    ref reg do_store,
    ref reg [7:0] DataSize,
    ref reg [`REGLEN : 0] eff_addr,
    ref reg write_to_rd,
    input logic is_wide,
    const ref logic [`REGLEN : 0] v2,
    const ref logic [`REGLEN : 0] v1,
    input logic [3:0] comp_val
);
    unique case(func5)
    `LOAD_RESERVED: out_val <= is_wide ? {{32{read_value[31]}}, read_value[31:0] } : read_value;
    `STORE_CONDITIONAL: begin end
    default: HandleAMOFinish(func5, read_value, rs1_v, rs2_v, out_val, write_value, do_store, DataSize, eff_addr, write_to_rd, is_wide, v2, v1, comp_val);
    endcase
endtask

task automatic HandleAMOFinish(
    const ref logic [4:0] func5,
    const ref logic [`REGLEN : 0] read_value,
    const ref logic [`REGLEN : 0] rs1_v,
    const ref logic [`REGLEN : 0] rs2_v,
    ref reg [`REGLEN : 0] out_val,
    ref reg [`REGLEN : 0] write_value,
    ref reg do_store,
    ref reg [7:0] DataSize,
    ref reg [`REGLEN : 0] eff_addr,
    ref reg write_to_rd,
    input logic is_wide,
    const ref logic [`REGLEN : 0] v2,
    const ref logic [`REGLEN : 0] v1,
    input logic [3:0] comp_val
);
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

endpackage
