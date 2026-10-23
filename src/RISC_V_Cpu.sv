module RISC_V_Cpu(clock, do_load_o, do_store_o, DataSize, eff_addr, write_value, load_done_in, read_value_o, store_done_in, RX, TX, enable);
`include "Defines.v"
input wire clock;

// Memory ports
output wire do_store_o;
output reg [`REGLEN : 0] write_value = 0;
input wire load_done_in;
input wire [`REGLEN : 0] read_value_o;
output wire [`REGLEN : 0] eff_addr;
output wire do_load_o;
output wire [7:0] DataSize;
input wire store_done_in;
input wire RX;
output wire TX;
input wire enable;

// CPU registers
reg [`REGLEN : 0] registers[32] =  '{default: '0};
(* mark_debug = "true" *) reg [`REGLEN : 0] PC = 64'h1FF000;
(* mark_debug = "true" *) reg [31:0] current_insn = 0;
wire [1:0] current_mode;
// U - 0
// S - 1
// M - 3


reg [`REGLEN : 0] fetch_eff_addr = 0;

// Out vals
wire [`REGLEN : 0] mmu_val;
wire [`REGLEN : 0] alu_val;
wire [`REGLEN : 0] bu_val;
wire [`REGLEN : 0] new_pc_bu;
wire [`REGLEN : 0] csr_read;

// Temp registers
reg [`REGLEN : 0] t1 = 0;
reg [`REGLEN : 0] t2 = 0;

// MMU
reg [`REGLEN : 0] out_val = 0;
wire mmu_do_load;
reg fetch_do_load = 0;

wire [63:0] SATP;
wire SATP_update;
reg IS_BARE = 1;

wire mmu_do_store;
wire [7:0] mmu_data_size;
reg [7:0] fetch_data_size = 0;

reg write_to_rd = 0;
reg [`REGLEN : 0] mmu_eff_addr = 0;

// Flags
wire mmu_done;
wire alu_done;
wire bu_done;
wire csr_hndl_done;
reg submodule_reset = 0;

// Illegal instruction flags from subsystems
wire ill_alu;
wire ill_mmu;
wire ill_bu;
wire ill_CSR_hndl;

reg clear_illegal = 0;

// Write RD instructions flags from subsystems
wire RD_alu;
wire RD_mmu;
wire RD_bu;
wire RD_CSR_hndl;

reg raise_exe = 0;
reg [5:0] exe_code = 0;

wire interrupt_pending;
reg exe_interrupt = 0;

typedef enum bit[3:0]
{
    Fetch,
    Decode,
    EXE_RESET,
    Execute,
    // Memory,
    WriteBack
} cpu_state_e;

(* mark_debug = "true" *) cpu_state_e state = Fetch;

wire [63:0] mtime;
wire [63:0] mtimecmp;

wire [63:0] read_value;

wire [63:0] mtimecmp_new_val;
wire write_mtimecmp;

reg load_done = 0;
reg store_done = 0;

wire do_tbl_flush;
wire tlb_flushing;

reg update_tlb = 0;
wire tlb_hit;
wire[63:0] tlb_out;
reg [26:0] insn_tlb = 0;
reg [43:0] ppn_tlb = 0;

typedef enum bit[3:0]
{
    Idle_va,
    Initial_va,
    St1_va,
    St2_va,
    St3_va,
    Finalize_va,
    Error_st
} va_translate_e;

va_translate_e state_va = Idle_va;

reg[1:0] trans_lvl = 0;
wire [55:0] trans_base = {SATP[43:0], {12{1'b0}}};
reg [55:0] trans_a = 0;
wire [63:0] PTE_read = read_value;
reg PTE_valid = 0;
reg [20:12] VPN_p = 0;


wire U_p = PTE_read[4];
wire EXE_p = PTE_read[3];
wire WRITE_p = PTE_read[2];
wire READ_p = PTE_read[1];
wire VALID_p = PTE_read[0];

wire s_interrupt;

// Uses read_value instead of current_insn bcs in the DECODE setup current_isns isn't set yet
wire is_normal = 1;//  read_value[1:0] == 2'b11;

wire[4:0] reg_source1 = is_normal ? read_value[19:15] : 0;//rvc_rs1(read_value[15:0]);
wire[4:0] reg_source2 = is_normal ? read_value[24:20] : 0;//rvc_rs2(read_value[15:0]);
wire [4:0] rd = /*current_insn[1:0] == 2'b11*/ 1 ? current_insn[11:7] : 0; //rvc_rd(current_insn[15:0]);

// MRET PC
wire [63:0] new_pc_mret;
wire use_new_mret_pc;

reg do_load_main = 0;
reg do_store_main = 0;
reg [63:0] eff_addr_phy = 0;

wire do_load_va = mmu_do_load | fetch_do_load;
wire [63:0] va_addr = fetch_do_load ? fetch_eff_addr : mmu_eff_addr;
wire do_trans = (do_load_va | mmu_do_store);
reg old_do_trans = 0;
wire new_trans = do_trans ^ old_do_trans;

wire SUM;
wire MXR;
wire MPRV;

wire trans_active = !IS_BARE && (current_mode != 3 || (MPRV && !fetch_do_load));
//reg trans_active = 0;

reg trans_done = 0;
reg [7:0] main_data_size = 0;

wire do_load = trans_active ? do_load_main  : do_load_va;
wire do_store = trans_active ? do_store_main : mmu_do_store;
assign eff_addr = trans_active ? eff_addr_phy : va_addr;

wire [7:0] va_data_size = fetch_data_size | mmu_data_size;

assign DataSize = trans_active ? main_data_size : va_data_size;

IOMMU iommu(
    .clock(clock),
    .do_load_in(do_load),
    .do_store_in(do_store),
    .phy_addr_in(eff_addr),
    .write_value_in(write_value),
    .read_value_mem(read_value_o),
    .out_val(read_value),
    .do_load_out(do_load_o),
    .do_store_out(do_store_o),
    .MTIME(mtime),
    .MTIMECMP(mtimecmp),
    .mtimecmp_new_val(mtimecmp_new_val),
    .write_mtimecmp(write_mtimecmp),
    .load_done(load_done_in),
    .load_done_out(load_done),
    .store_done(store_done_in),
    .store_done_out(store_done),
    .RX(RX),
    .TX(TX),
    .reset(enable),
    .s_interrupt(s_interrupt)
);

MMU mmu(
    .clock(clock),
    .current_insn(current_insn),
    .rs1_v(t1),
    .rs2_v(t2),
    .out_val(mmu_val),
    .do_load(mmu_do_load),
    .do_store(mmu_do_store),
    .load_done(load_done & (!trans_active | trans_done)),
    .done(mmu_done),
    .reset(submodule_reset),
    .eff_addr(mmu_eff_addr),
    .read_value(read_value),
    .DataSize(mmu_data_size),
    .write_value(write_value),
    .write_to_rd(RD_mmu),
    .illegal_insn(ill_mmu),
    .clear_illegal(clear_illegal),
    .store_done(store_done)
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
    .use_new_pc(use_new_mret_pc),
    .SATP_o(SATP),
    .SATP_update(SATP_update),
    .SUM(SUM),
    .MXR(MXR),
    .raise_exe(raise_exe),
    .exe_code(exe_code),
    .interrupt_pending(interrupt_pending),
    .exe_interrupt(exe_interrupt),
    .mtime_o(mtime),
    .mtimecmp_o(mtimecmp),
    .mtimecmp_new_val(mtimecmp_new_val),
    .write_mtimecmp(write_mtimecmp),
    .reset_mod(enable),
    .trap_value(va_addr),
    .MPRV(MPRV),
    .do_flush(do_tbl_flush),
    .s_interrupt(s_interrupt)
);

TLB tlb
(
    .clock(clock),
    .va(va_addr),
    .phys_addr(tlb_out),
    .hit(tlb_hit),
    .reset(submodule_reset),
    .fetch(fetch_do_load),
    .store(mmu_do_store),
    .load(mmu_do_load),
    .write(update_tlb),
    .write_ppn(ppn_tlb),
    .flush(do_tbl_flush),
    .flushing(tlb_flushing),
    .read_p(READ_p),
    .write_p(WRITE_p),
    .exe_p(EXE_p)
);

task automatic RaiseExe(input logic [5:0] code);
    raise_exe <= 1;
    exe_code <= code;
endtask

always @(posedge clock) begin
    if (store_done) begin
        do_store_main <= 0;
    end
    if (load_done) begin
        do_load_main <= 0;
    end
    if(SATP_update)
        IS_BARE <= SATP[63:60] == 0;
    old_do_trans <= do_trans;
    update_tlb <= 0;
    if(do_trans && state_va == Idle_va && trans_active && (!trans_done || new_trans)) begin
        state_va <= Initial_va;
        trans_done <= 0;
    end
    if (raise_exe) begin
        raise_exe <= 0;
    end
    unique case(state_va)
        Idle_va: begin end
        Error_st: begin
            if (use_new_mret_pc) begin
                state_va <= Idle_va;
                state <= Fetch;
                PC <= new_pc_mret;
            end
            clear_illegal <= 1;
            trans_done <= 0;
            do_load_main <= 0;
            do_store_main <= 0;
            fetch_do_load <= 0; // Reset load
        end
        Initial_va: begin
            trans_a <= trans_base;
            trans_lvl <= 2;
            //`ifdef VERILATOR
              //  if(1) begin
            //`else
            if(CheckAdrAligment()) begin
            //`endif
                    state_va <= St1_va;
            end else begin
                state_va <= Error_st;
                RaiseExe(GetAddrMisalignedErrorCode());
                clear_illegal <= 1;
            end
            VPN_p <= va_addr[38:30];
            PTE_valid <= 1;
        end
        St1_va: begin
            if (tlb_hit) begin
                trans_done <= 1;
                state_va <= Idle_va;
                main_data_size <= va_data_size;
                do_store_main <= mmu_do_store;
                do_load_main <= do_load_va;
                eff_addr_phy <= tlb_out;
            end else begin
                // TODO: check if va_addr is valid
                eff_addr_phy <= {8'b0, trans_a + {{44{1'b0}}, VPN_p, 3'b000}};
                main_data_size <= 64;
                do_load_main <= 1;
                // PMA PMP check
                state_va <= St2_va;
            end
        end
        St2_va: begin
            if (load_done) begin
                do_load_main <= 0;
                PTE_valid <= 1;
                state_va <= St3_va;
            end
        end
        St3_va: begin
            if (!VALID_p) begin
                PTE_valid <= 0;
            end
            if (PTE_read[63] || |PTE_read[62:61] || |PTE_read[60:54]) begin
                PTE_valid <= 0;
            end
            if (!VALID_p || (WRITE_p && !READ_p)) begin
                PTE_valid <= 0;
            end
            if (READ_p || EXE_p) begin
                // update A and D bits
                // LEAF pte
                state_va <= Finalize_va;
                if (trans_lvl > 0) begin
                    // TODO: Check for misaligned superpages
                end
                unique case(current_mode)
                    `USER: begin
                        if (!U_p) begin
                            PTE_valid <= 0;
                        end
                    end
                    `SUPERVISOR: begin
                        if (U_p && !SUM) begin
                            PTE_valid <= 0;
                        end
                    end
                    `HYPERVISOR: begin end // Unimplemented
                    `MACHINE: begin
                        // TODO: check MPRV and MPP
                    end
                endcase
                if ((mmu_do_load && !READ_p) ||
                    (mmu_do_store && !WRITE_p) ||
                    (fetch_do_load && !EXE_p))
                begin
                    PTE_valid <= 0;
                end
            end else if (trans_lvl != 0 && VALID_p) begin
                state_va <= St1_va;
                if (trans_lvl == 2) begin
                    VPN_p <= va_addr[29:21];
                end else begin
                    VPN_p <= va_addr[20:12];
                end
                trans_lvl <= trans_lvl - 2'b1;
                trans_a <= {PTE_read[53:10], {12{1'b0}}};
            end else begin
                PTE_valid <= 0;
                state_va <= Error_st;
                RaiseExe(GetPageFaultErrorCode());
            end
        end
        Finalize_va: begin
            if(PTE_valid) begin
                do_load_main <= do_load_va;
                state_va <= Idle_va;
                do_store_main <= mmu_do_store;
                //$display("TRANSDONE");
            end else begin
                state_va <= Error_st;
                RaiseExe(GetPageFaultErrorCode());
            end

            eff_addr_phy[11:0] <= va_addr[11:0];

            // TODO: gigapages
            if (trans_lvl == 1) begin
                eff_addr_phy[20:12] <= va_addr[20:12];
                eff_addr_phy[55:21] <= PTE_read[53:19];

                ppn_tlb[8:0] <= va_addr[20:12];
                ppn_tlb[43:9] <= PTE_read[53:19];
            end else begin
                eff_addr_phy[55:12] <= PTE_read[53:10];
                ppn_tlb <= PTE_read[53:10];
            end

            eff_addr_phy[63:56] <= 0;
            main_data_size <= va_data_size;

            trans_done <= 1;

            update_tlb <= 1;
        end
        default: `UNREACHABLE
    endcase


    unique case(state)
    Fetch: begin
        clear_illegal <= 0;
        fetch_data_size <= 32;

        if (exe_interrupt) begin
            fetch_eff_addr <= new_pc_mret;
            PC <= new_pc_mret;
        end else
            fetch_eff_addr <= PC;

            // Hack for interrupt to go to proper PC
        if ((!(clear_illegal & exe_interrupt)) & enable & !tlb_flushing) begin
            state <= Decode;
            fetch_do_load <= 1;
        end
    end
    Decode: begin
        // Wait until data is retrived
        exe_interrupt <= 0;
        if(load_done && state_va == Idle_va) begin
            fetch_do_load <= 0;
            fetch_data_size <= 0;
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
                $display("Illegal insn detected Insn: %h PC: %h. MMU Active: %b Exiting", current_insn, PC, trans_active);
                if(trans_active) begin
                    $display("PHY addr: %h", eff_addr_phy);
                end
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
            PC <=  PC + 4; //current_insn[1:0] == 2'b11 ? PC + 4 : PC + 2;
        state <= Fetch;

        if (interrupt_pending) begin
            exe_interrupt <= 1;
        end
    end
    default: `UNREACHABLE
    endcase
end

function bit CheckAdrAligment();
case (va_data_size)
    8: return 1;
    16: return ~va_addr[0];
    32: return va_addr[1:0] == 0;
    64: return va_addr[2:0] == 0;
    default: return 0; // invalid Addr
endcase
endfunction

function bit[5:0] GetPageFaultErrorCode();
    if(state == Decode)
        return 12;
    else begin
        if (mmu_do_load) begin
            return 13;
        end else begin
            return 15;
        end
    end
endfunction
function bit[5:0] GetAddrMisalignedErrorCode();
    if(state == Decode)
        return 0;
    else begin
        if (mmu_do_load) begin
            return 4;
        end else begin
            return 6;
        end
    end
endfunction
function [4:0] rvc_rs1(input [15:0] insn);
    reg [1:0] op;
    reg [2:0] funct3;
    begin
        op     = insn[1:0];
        funct3 = insn[15:13];
        case (op)
            2'b00: begin return (funct3 == 3'b000 ? 5'd2 : {2'b01, insn[9:7]});  end
            2'b01: begin
                casez (funct3)
                    3'b0??: return insn[11:7];
                    3'b1??: return {2'b01, insn[9:7]};
                    default: return 30;
                endcase
            end
            2'b10: begin
                casez (funct3)
                    3'b?00: return insn[11:7];
                    default: return 5'd2;
                endcase
            end
            default: return 31; // illegal in this context, don't care
        endcase
    end
endfunction
function [4:0] rvc_rs2(input [15:0] insn);
    begin
        casez (insn[1:0])
            2'b0?: return {2'b01, insn[4:2]};
            2'b10: return insn[6:2];
            default: return 5'bxxxxx;
        endcase
    end
endfunction
function [4:0] rvc_rd(input [15:0] insn);
    begin
        casez (insn[1:0])
            2'b00: return {2'b01, insn[4:2]};
            2'b01: return (insn[15:13] == 3'b100 ? {2'b01, insn[9:7]} : {insn[11:7]});
            2'b10: begin
                if(current_insn[15:12] == 4'b1001 && current_insn[6:2] == 5'd0)
                    return 5'd1;
                else
                    return insn[11:7];
            end
            default: return 5'bxxxxx;
        endcase
    end
endfunction
endmodule
