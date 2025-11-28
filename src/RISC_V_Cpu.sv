module RISC_V_Cpu(clock, do_load, do_store, DataSize, eff_addr, write_value, load_done, read_value);
`include "Defines.v"
input wire clock;

// Memory ports
output reg do_store;
output reg [`REGLEN : 0] write_value;
input wire load_done;
input wire [`REGLEN : 0] read_value;
output reg [`REGLEN : 0] eff_addr;
output reg do_load;
output reg [7:0] DataSize;

reg [`REGLEN : 0] registers[32];
reg [`REGLEN : 0] PC;

reg [31:0] current_insn;

reg [`REGLEN : 0] t1 = 0;
reg [`REGLEN : 0] t2 = 0;

// MMU
reg [`REGLEN : 0] out_val = 0;
// wire do_load;
// wire do_store;
// reg load_done;

reg write_to_rd;

wire mmu_done;
wire alu_done;
wire bu_done;
reg submodule_reset = 0;

// Illegal insrtuctions flags fomrn subsystems
wire ill_alu;
wire ill_mmu;
wire ill_bu;

reg clear_illegal = 0;
// reg [`REGLEN : 0] eff_addr_mmu = 0;
// reg [`REGLEN : 0] read_value_mmu = 0;
// reg [7:0] DataSizeMMU = 0;
//  wire [`REGLEN : 0] write_value_mmu;

wire [4:0] rd = current_insn[11:7];

// Uses read_value instead of current_insn bcs in the DECODE setup current_isns isn't set yet
wire[4:0] reg_source1 = read_value[19:15];
wire[4:0] reg_source2 = read_value[24:20];

typedef enum bit[3:0]
{
    Fetch,
    Decode,
    EXE_RESET,
    Execute,
    // Memory,
    WriteBack
} cpu_state_e;

cpu_state_e state = Fetch;

MMU mmu(
    .clock(clock),
    .current_insn(current_insn),
    .rs1_v(t1),
    .rs2_v(t2),
    .out_val(out_val),
    .do_load(do_load),
    .do_store(do_store),
    .load_done(load_done),
    .done(mmu_done),
    .reset(submodule_reset),
    .eff_addr(eff_addr),
    .read_value(read_value),
    .DataSize(DataSize),
    .write_value(write_value),
    .write_to_rd(write_to_rd),
    .illegal_insn(ill_mmu),
    .clear_illegal(clear_illegal)
);

ALU_handler aluh(
    .clock(clock),
    .current_insn(current_insn),
    .reg1(t1),
    .reg2(t2),
    .reset(submodule_reset),
    .to_write(out_val),
    .write_to_rd(write_to_rd),
    .PC(PC),
    .done(alu_done),
    .illegal_insn(ill_alu),
    .clear_illegal(clear_illegal)
);

BranchUnit bu(
    .clock(clock),
    .current_insn(current_insn),
    .reg1(t1),
    .reg2(t1),
    .PC(PC),
    .reset(submodule_reset),
    .done(bu_done),
    .write_rd(write_to_rd),
    .new_Rd(out_val),
    .new_PC(PC),
    .illegal_insn(ill_bu),
    .clear_illegal(clear_illegal)
);

always @(posedge clock) begin
    unique case(state)
    Fetch: begin
        clear_illegal <= 0;
        do_load <= 1;
        do_store <= 0;
        DataSize <= 32;
        eff_addr <= PC;
        state <= Decode;
    end
    Decode: begin
        // Wait until data is retrived
        if(load_done) begin
            do_load <= 0;
            current_insn <= read_value[31 : 0];
            t1 <= registers[reg_source1];
            t2 <= registers[reg_source2];
            state <= EXE_RESET;
        end
    end
    EXE_RESET: begin
        submodule_reset <= 1;
        state <= Execute;
    end
    Execute: begin
        if(ill_alu & ill_bu & ill_mmu) begin
            // No subsystem managed to parse the insn
            clear_illegal <= 1;
            $stop();
        end
        submodule_reset <= 0;
        if(mmu_done | alu_done | bu_done)
            state <= WriteBack;
    end
    WriteBack: begin
        clear_illegal <= 1;
        if(write_to_rd && rd != 0)
            registers[rd] <= out_val;
        PC <= PC + 4;
        state <= Fetch;
    end
    endcase
end

endmodule
