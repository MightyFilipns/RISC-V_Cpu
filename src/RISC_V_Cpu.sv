module RISC_V_Cpu(clock, do_load, do_store, DataSize, eff_addr, write_value, load_done, read_value);
`include "Defines.v"
input wire clock;

// Memory ports
output wire do_store;
output reg [`REGLEN : 0] write_value;
input wire load_done;
input wire [`REGLEN : 0] read_value;
output wire [`REGLEN : 0] eff_addr;
output wire do_load;
output wire [7:0] DataSize;

// CPU registers
reg [`REGLEN : 0] registers[32];
reg [`REGLEN : 0] PC;
reg [31:0] current_insn;
reg [1:0] current_mode = 3;

reg [`REGLEN : 0] fetch_eff_addr;

// Out vals
reg [`REGLEN : 0] mmu_val;
reg [`REGLEN : 0] alu_val;
reg [`REGLEN : 0] bu_val;
reg [`REGLEN : 0] new_pc_bu;
reg [`REGLEN : 0] csr_read;

// Temp registers
reg [`REGLEN : 0] t1;
reg [`REGLEN : 0] t2;

// MMU
reg [`REGLEN : 0] out_val = 0;
reg mmu_do_load = 0;
reg fetch_do_load;

reg mmu_do_store;
reg [7:0] mmu_data_size;
reg [7:0] fetch_data_size;

reg write_to_rd;
reg [`REGLEN : 0] mmu_eff_addr;

// Flags
wire mmu_done;
wire alu_done;
wire bu_done;
wire csr_hndl_done;
reg submodule_reset;

// Illegal instruction flags from subsystems
wire ill_alu;
wire ill_mmu;
wire ill_bu;
wire ill_CSR_hndl;

reg clear_illegal;

// Write RD instructions flags from subsystems
wire RD_alu;
wire RD_mmu;
wire RD_bu;
wire RD_CSR_hndl;

// Uses read_value instead of current_insn bcs in the DECODE setup current_isns isn't set yet
wire[4:0] reg_source1 = read_value[19:15];
wire[4:0] reg_source2 = read_value[24:20];
wire [4:0] rd = current_insn[11:7];

// MRET PC
wire [63:0] new_pc_mret;
wire use_new_mret_pc;

assign do_load = mmu_do_load | fetch_do_load;
assign do_store = mmu_do_store;
assign eff_addr = fetch_do_load ? fetch_eff_addr : mmu_eff_addr;
assign DataSize = fetch_data_size | mmu_data_size;

`ifndef SYNTHESIS
initial registers[2] = 2500;  // Stack pointer
initial registers[1] = 1500;  // Return pointer
//initial registers[10] = 5;  // First func argument  b
//initial registers[11] = 6;  // Second func argument f
`endif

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
    .out_val(mmu_val),
    .do_load(mmu_do_load),
    .do_store(mmu_do_store),
    .load_done(load_done),
    .done(mmu_done),
    .reset(submodule_reset),
    .eff_addr(mmu_eff_addr),
    .read_value(read_value),
    .DataSize(mmu_data_size),
    .write_value(write_value),
    .write_to_rd(RD_mmu),
    .illegal_insn(ill_mmu),
    .clear_illegal(clear_illegal)
);

ALU_handler aluh(
    .clock(clock),
    .current_insn(current_insn),
    .reg1(t1),
    .reg2(t2),
    .reset(submodule_reset),
    .to_write(alu_val),
    .write_to_rd(RD_alu),
    .PC(PC),
    .done(alu_done),
    .illegal_insn(ill_alu),
    .clear_illegal(clear_illegal)
);

BranchUnit bu(
    .clock(clock),
    .current_insn(current_insn),
    .reg1(t1),
    .reg2(t2),
    .PC(PC),
    .reset(submodule_reset),
    .done(bu_done),
    .write_rd(RD_bu),
    .new_Rd(bu_val),
    .new_PC(new_pc_bu),
    .illegal_insn(ill_bu),
    .clear_illegal(clear_illegal)
);

CSR_Handler CSR_hndl(
    .clock(clock),
    .val1(t1),
    .current_insn(current_insn),
    .illegal_insn(ill_CSR_hndl),
    .clear_illegal(clear_illegal),
    .reset(submodule_reset),
    .current_privilege(current_mode),
    .insn_retired(state == WriteBack),
    .read_csr(csr_read),
    .write_rd(RD_CSR_hndl),
    .done(csr_hndl_done),
    .new_pc(new_pc_mret),
    .current_pc(PC),
    .use_new_pc(use_new_mret_pc)
);

always @(posedge clock) begin
    unique case(state)
    Fetch: begin
        clear_illegal <= 0;
        fetch_do_load <= 1;
        fetch_data_size <= 32;
        fetch_eff_addr <= PC;
        state <= Decode;
    end
    Decode: begin
        // Wait until data is retrived
        fetch_data_size <= 0;
        if(load_done) begin
            fetch_do_load <= 0;
            current_insn <= read_value[31 : 0];
            t1 <= registers[reg_source1];
            t2 <= registers[reg_source2];
            state <= EXE_RESET;
        end
    end
    EXE_RESET: begin
        // $display("Insn: %X PC: %x", current_insn, PC);
        submodule_reset <= 1;
        state <= Execute;
    end
    Execute: begin
        if(ill_alu & ill_bu & ill_mmu & ill_CSR_hndl) begin
            // No subsystem managed to parse the insn
            clear_illegal <= 1;
            `ifndef SYNTHESIS
                $display("Illegal insn detected. Exiting");
                $finish();
            `endif
        end
        submodule_reset <= 0;
        // TODO: only one can be active at the same time. Check this.
        if(mmu_done | alu_done | bu_done | csr_hndl_done) begin
            if (mmu_done)
                out_val <= mmu_val;
            if (alu_done)
                out_val <= alu_val;
            if (bu_done)
                out_val <= bu_val;
            if(csr_hndl_done)
                out_val <= csr_read;

            if(bu_done)
                write_to_rd <= RD_bu;
            else if (mmu_done)
                write_to_rd <= RD_mmu;
            else if (alu_done)
                write_to_rd <= RD_alu;
            else if (csr_hndl_done)
                write_to_rd <= RD_CSR_hndl;
            else
                write_to_rd <= 0;
            state <= WriteBack;
        end
    end
    WriteBack: begin
        clear_illegal <= 1;
        if(write_to_rd && rd != 0) begin
            registers[rd] <= out_val;
        end
        if(~ill_bu)
            PC <= new_pc_bu;
        else if(use_new_mret_pc)
            PC <= new_pc_mret;
        else
            PC <= PC + 4;
        state <= Fetch;
    end
    endcase
end

endmodule
