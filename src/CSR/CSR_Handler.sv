module CSR_Handler(clock, val1, current_insn, illegal_insn, clear_illegal, reset, current_privilege, insn_retired, read_csr, write_rd, done, new_pc, current_pc, use_new_pc, SATP_o, SATP_update, SUM, MXR, raise_exe, exe_code, interrupt_pending, exe_interrupt,
mtime_o, mtimecmp_o, mtimecmp_new_val, write_mtimecmp, reset_mod, trap_value, MPRV, do_flush, s_interrupt);
`ifdef VERILATOR
    `include "Defines.v"
`else
    `include "../Defines.v"
`endif
input wire clock;
input wire [63:0] val1;
input wire [31 : 0] current_insn;
output reg illegal_insn;
input wire clear_illegal;
input wire reset;
output reg [1 : 0] current_privilege;
input wire insn_retired;
output reg [`REGLEN : 0] read_csr;
output reg done;
output reg write_rd;
input wire[63:0] current_pc;
output wire [63:0] new_pc;
output reg use_new_pc;
output wire [63:0] SATP_o;
output reg SATP_update;

output wire SUM;
output wire MXR;
output wire MPRV;

input wire raise_exe;
input wire [5:0] exe_code;
input wire [63:0] trap_value;

output reg interrupt_pending;
input wire exe_interrupt;

output wire [63:0] mtime_o;
output wire [63:0] mtimecmp_o;

input wire [63:0] mtimecmp_new_val;
input wire write_mtimecmp;
input wire reset_mod;

output reg do_flush;
input wire s_interrupt;
`define ILL_INSN 2

reg[63:0] val1_local = 0;
reg[2:0] f3 = 0; //current_insn[14:12];
wire[63:0] uimm = {{59{1'b0}}, current_insn[19:15]};
wire[4:0] rs1 = current_insn[19:15];
wire[4:0] rd = current_insn[11:7];

`define MPRV 17

`define DEF_CSR(name, ID) reg [`REGLEN:0] name = 0; localparam name``_ID = ID;
`define DEF_CSR_L(name, ID, L) reg [L-1:0] name = 0; localparam name``_ID = ID;
`define DEF_CSR_SHADOW(name, ID) localparam name``_ID = ID;
`define RET_CSR(name) name``_ID: v <= name;

`define RET_CSR_SHADOW(name, name2) name``_ID: v <= name2;

// SSTATUS_ID: WriteToSSTATUS(inp);

`define WRT_CSR(name) name``_ID: WriteTo``name``(inp);
`define WRT_CSR_ZERO(name) name``_ID: begin end

reg [63:0] MTIME = 0;
reg [63:0] MTIMECMP = 64'hFFFF_FFFF_FFFF_FFFF;

reg [38:0] new_pc_r = 0;
assign new_pc = {{25{new_pc_r[38]}}, new_pc_r};

// U mode CSRS
/*
`DEF_CSR(FCSR, 'h003)
localparam FRM_ID = 'h002;
localparam FFLAGS_ID = 'h001;*/
`DEF_CSR_SHADOW(TIME, 'hC01)
`DEF_CSR_SHADOW(CYCLE, 'hC00)
`DEF_CSR_SHADOW(INSTRET, 'hC02)

`DEF_CSR_SHADOW(SIP, 'h144)
`DEF_CSR_SHADOW(SIE, 'h104)

// MISA: read-only constant
localparam        MISA_ID = 'h301;
localparam [63:0] MISA_v  = (64'd2 << 62)   // MXL = 2 (64-bit)
                          | (64'd1 << 0)    // A
                          | (64'd1 << 8)    // I
                          | (64'd1 << 12)   // M
                          | (64'd1 << 18)   // S (supervisor)
                          | (64'd1 << 20);  // U (user)
                          // | (64'd1 << 2) // C, when implemented

// M mode CSRs
//`DEF_CSR(MISA, 'h301)
`DEF_CSR(MVENDORID, 'hF11)
`DEF_CSR(MARCHID, 'hF12)
`DEF_CSR(MIMPID, 'hF13)
`DEF_CSR(MHARTID, 'hF14)
`DEF_CSR(MSTATUS, 'h300)
`DEF_CSR_L(MTVEC, 'h305, 39) // 39
`DEF_CSR_L(MEDELEG, 'h302, 19) // 19
`DEF_CSR_L(MIDELEG, 'h303, 11) // 11
`DEF_CSR(MIP, 'h344)
`DEF_CSR(MIE, 'h304)
// `DEF_CSR(MCYCLE, 'hB00)
`DEF_CSR_SHADOW(MCYCLE, 'hB00)
`DEF_CSR(MINSTRET, 'hB02)
`DEF_CSR(MCOUNTEREN, 'h306)
`DEF_CSR_SHADOW(MCOUNTINHIBIT, 'h320)
`DEF_CSR(MSCRATCH, 'h340)
`DEF_CSR_L(MEPC, 'h341, 39) // 39
`DEF_CSR_L(MCAUSE, 'h342, 6) // 6

`DEF_CSR_L(MTVAL, 'h343, 39) // 39
`DEF_CSR(MCONFIGPTR, 'hF15)
`DEF_CSR(MENVCFG, 'h30A)

`DEF_CSR_SHADOW(SSTATUS, 'h100)
`DEF_CSR_L(STVEC, 'h105, 39) // 39
// `DEF_CSR(SIP, 'h144)
// `DEF_CSR(SIE, 'h104)
`DEF_CSR(SCOUNTEREN, 'h106)
`DEF_CSR(SSCRATCH, 'h140)
`DEF_CSR_L(SEPC, 'h141, 39) // 39
`DEF_CSR_L(SCAUSE, 'h142, 6) // 6
`DEF_CSR_L(STVAL, 'h143, 39) // 39
`DEF_CSR(SENVCFG, 'h10A)
`DEF_CSR(SATP, 'h180)
`DEF_CSR(STIMECMP, 'h14D)

// Perf CSRs
`DEF_CSR_SHADOW(MHPMCOUNTER3,  'hB03)
`DEF_CSR_SHADOW(MHPMCOUNTER4,  'hB04)
`DEF_CSR_SHADOW(MHPMCOUNTER5,  'hB05)
`DEF_CSR_SHADOW(MHPMCOUNTER6,  'hB06)
`DEF_CSR_SHADOW(MHPMCOUNTER7,  'hB07)
`DEF_CSR_SHADOW(MHPMCOUNTER8,  'hB08)
`DEF_CSR_SHADOW(MHPMCOUNTER9,  'hB09)
`DEF_CSR_SHADOW(MHPMCOUNTER10, 'hB0A)
`DEF_CSR_SHADOW(MHPMCOUNTER11, 'hB0B)
`DEF_CSR_SHADOW(MHPMCOUNTER12, 'hB0C)
`DEF_CSR_SHADOW(MHPMCOUNTER13, 'hB0D)
`DEF_CSR_SHADOW(MHPMCOUNTER14, 'hB0E)
`DEF_CSR_SHADOW(MHPMCOUNTER15, 'hB0F)
`DEF_CSR_SHADOW(MHPMCOUNTER16, 'hB10)
`DEF_CSR_SHADOW(MHPMCOUNTER17, 'hB11)
`DEF_CSR_SHADOW(MHPMCOUNTER18, 'hB12)
`DEF_CSR_SHADOW(MHPMCOUNTER19, 'hB13)
`DEF_CSR_SHADOW(MHPMCOUNTER20, 'hB14)
`DEF_CSR_SHADOW(MHPMCOUNTER21, 'hB15)
`DEF_CSR_SHADOW(MHPMCOUNTER22, 'hB16)
`DEF_CSR_SHADOW(MHPMCOUNTER23, 'hB17)
`DEF_CSR_SHADOW(MHPMCOUNTER24, 'hB18)
`DEF_CSR_SHADOW(MHPMCOUNTER25, 'hB19)
`DEF_CSR_SHADOW(MHPMCOUNTER26, 'hB1A)
`DEF_CSR_SHADOW(MHPMCOUNTER27, 'hB1B)
`DEF_CSR_SHADOW(MHPMCOUNTER28, 'hB1C)
`DEF_CSR_SHADOW(MHPMCOUNTER29, 'hB1D)
`DEF_CSR_SHADOW(MHPMCOUNTER30, 'hB1E)
`DEF_CSR_SHADOW(MHPMCOUNTER31, 'hB1F)

`DEF_CSR_SHADOW(MHPMEVENT3,  'h323)
`DEF_CSR_SHADOW(MHPMEVENT4,  'h324)
`DEF_CSR_SHADOW(MHPMEVENT5,  'h325)
`DEF_CSR_SHADOW(MHPMEVENT6,  'h326)
`DEF_CSR_SHADOW(MHPMEVENT7,  'h327)
`DEF_CSR_SHADOW(MHPMEVENT8,  'h328)
`DEF_CSR_SHADOW(MHPMEVENT9,  'h329)
`DEF_CSR_SHADOW(MHPMEVENT10, 'h32A)
`DEF_CSR_SHADOW(MHPMEVENT11, 'h32B)
`DEF_CSR_SHADOW(MHPMEVENT12, 'h32C)
`DEF_CSR_SHADOW(MHPMEVENT13, 'h32D)
`DEF_CSR_SHADOW(MHPMEVENT14, 'h32E)
`DEF_CSR_SHADOW(MHPMEVENT15, 'h32F)
`DEF_CSR_SHADOW(MHPMEVENT16, 'h330)
`DEF_CSR_SHADOW(MHPMEVENT17, 'h331)
`DEF_CSR_SHADOW(MHPMEVENT18, 'h332)
`DEF_CSR_SHADOW(MHPMEVENT19, 'h333)
`DEF_CSR_SHADOW(MHPMEVENT20, 'h334)
`DEF_CSR_SHADOW(MHPMEVENT21, 'h335)
`DEF_CSR_SHADOW(MHPMEVENT22, 'h336)
`DEF_CSR_SHADOW(MHPMEVENT23, 'h337)
`DEF_CSR_SHADOW(MHPMEVENT24, 'h338)
`DEF_CSR_SHADOW(MHPMEVENT25, 'h339)
`DEF_CSR_SHADOW(MHPMEVENT26, 'h33A)
`DEF_CSR_SHADOW(MHPMEVENT27, 'h33B)
`DEF_CSR_SHADOW(MHPMEVENT28, 'h33C)
`DEF_CSR_SHADOW(MHPMEVENT29, 'h33D)
`DEF_CSR_SHADOW(MHPMEVENT30, 'h33E)
`DEF_CSR_SHADOW(MHPMEVENT31, 'h33F)

initial STIMECMP = 64'hFFFF_FFFF_FFFF_FFFF;

`define SIE 1
`define SPIE 5
`define SPP 8

`define MPV 39
`define MIE 3
`define MPIE 7
`define MPP 12:11

`define STCE 63

wire[3:0] VIRTUAL_MODE = SATP[63:60]; 

reg [11 : 0] CSRi = 0; 

wire read_only_reg = CSRi[11:10] == 2'b11;
wire [1:0] min_privlg = current_insn[29:28];

wire [11:0] f12 = current_insn[31:20];

reg can_write = 0;

reg can_read = 0;

assign mtime_o = MTIME;
assign mtimecmp_o = MTIMECMP;
assign SATP_o = SATP;
assign SUM = MSTATUS[18];
assign MXR = MSTATUS[19];
assign MPRV = MSTATUS[`MPRV];

typedef enum bit[3:0]
{
    Idle,
    Reset,
    Decode,
    CSR_Handle,
    ECALL_Handle
} csr_decode_state;

csr_decode_state state = Idle;

reg [5:0] interrupt_code;

`define MTIP 7 // machine timer interrupt
`define STIP 5 // supervisor timer interrupt

`define MEIP 11
`define SEIP 9

`define MTIE 7
`define STIE 5

function bit CanFireInterupt(bit[1:0] target_prvlg, bit[5:0] cause);

    if (target_prvlg > current_privilege) begin
        return MIE[cause];
    end
    if (target_prvlg == current_privilege) begin
        if (current_privilege == `MACHINE && MSTATUS[`MIE] && MIE[cause]) begin
            return 1;
        end else
        if (current_privilege == `SUPERVISOR && MSTATUS[`SIE] && MIE[cause]) begin
            return 1;
        end else begin
            return 0;
        end
    end
    if(target_prvlg < current_privilege)
        return 0;

    return 0;
endfunction

reg do_csr_write = 0;
reg [63:0]csr_w_val = 0;

always @(posedge clock) begin
    /*
    if(!reset_mod) begin
        SetupCSRs();
    end
    else begin
*/
    MTIME <= MTIME + 1;
    if (write_mtimecmp) begin
        MTIMECMP <= mtimecmp_new_val;
        MIP[`MTIP] <= 0;
    end



    if (MTIME >= MTIMECMP) begin
        MIP[`MTIP] <= 1;
    end

    if (MTIME >= STIMECMP) begin
        MIP[`STIP] <= 1;
    end

    if(MIP[`MTIP]) begin
        if (CanFireInterupt(`MACHINE, 7)) begin
            interrupt_pending <= 1;
            interrupt_code <= 7;
        end
    end

    if (MIP[`STIP]) begin
        if (CanFireInterupt(`SUPERVISOR, 5)) begin
            interrupt_pending <= 1;
            interrupt_code <= 5;
        end
    end

    if(s_interrupt) begin
        if (CanFireInterupt(`SUPERVISOR, 9)) begin
            interrupt_pending <= 1;
            interrupt_code <= 9;
        end
    end
        
    if (exe_interrupt & interrupt_pending) begin
        DoException(1, interrupt_code, 0);
        interrupt_pending <= 0;
    end
    if(done)
        done <= 0;
    if(insn_retired)
        MINSTRET <= MINSTRET + 1;
    if(clear_illegal) begin
        illegal_insn <= 0;
        use_new_pc <= 0;
    end
    if(SATP_update == 1)
        SATP_update <= 0; 

    if(reset) 
        state <= Reset;
    if (raise_exe)
        DoException(0, exe_code, trap_value);

    if(do_flush)
        do_flush <= 0;

    case(state)
        Idle: begin end
        Reset: begin
            if(current_insn[6:0] == `SYSTEM) begin
                state <= Decode;
                f3 <= current_insn[14:12];
                CSRi <= current_insn[31 : 20];
                val1_local <= val1;
                can_read <= current_privilege >= min_privlg;
            end else begin
                state <= Idle;
                illegal_insn <= 1;
            end
        end
        Decode: begin
            HandleSYSTEM();
        end
        CSR_Handle: HandleCSR();
        ECALL_Handle: HandleSYSTEM_SPECIAL();
        default: begin end
    endcase
    if(do_csr_write) begin
        WriteCSR(csr_w_val);
        do_csr_write <= 0;
        interrupt_pending <= 0;
        done <= 1;
    end
    if(!reset_mod) begin
        SetupCSRs();
    end
end

task static HandleSYSTEM();
    if(f3 == `ECALL_EBREAK) begin
        state <= ECALL_Handle;
    end else begin
        ReadCSR();
        state <= CSR_Handle;
        // TODO: handle invalid f3 values
    end
    can_write <= !read_only_reg && current_privilege >= min_privlg;
endtask

reg[63:0] v = 0;

wire will_write = (f3[1:0] == 2'b01) || (rs1 != 0);

task automatic HandleCSR();
    unique case(f3)
    `CSRRW: HandleCSRRW();
    `CSRRC: HandleCSRRC();
    `CSRRS: HandleCSRRS();
    `CSRRWI: HandleCSRRWI();
    `CSRRCI: HandleCSRRCI();
    `CSRRSI: HandleCSRRSI();
    default: `UNREACHABLE // TODO: exception
    endcase
    done <= !will_write;
    state <= Idle;
endtask

task static HandleSYSTEM_SPECIAL();
    unique casez(f12)
    `MRET: HandleMRET();
    `SRET: HandleSRET();
    `ECALL: HandleECALL();
    `EBREAK: DoException(0, 3, 0);
    `WFI: begin /*$display("WFI exiting");*/ end
    `SFENCE_VMA: HandleSFENCE();
    default: begin /*$display("Unhandled SYSTEM f12: %h at %h", f12, current_pc);*/ end
    endcase
/*
    if(current_insn[15:0] == `C_EBREAK) begin
        DoException(0, 3, 0);
    end
*/
    interrupt_pending <= 0;
    state <= Idle;
    done <= 1;
endtask

task automatic DoException(input interrupt, input [5:0] code, input [63:0] val);
    // TODO: handle vectored mode
    logic [63:0] cause = {{interrupt, {57{1'b0}}, code}};
    if((interrupt ? MIDELEG[code[3:0]] : MEDELEG[code[4:0]]) && current_privilege != `MACHINE) begin
        WriteToSCAUSE(cause);
        new_pc_r <= STVEC;
        SEPC <= current_pc[38:0];
        STVAL <= val[38:0];
        MSTATUS[`SIE] <= 0;
        MSTATUS[`SPIE] <= MSTATUS[`SIE];
        MSTATUS[`SPP] <= current_privilege[0];
        current_privilege <= `SUPERVISOR;
    end else begin
        WriteToMCAUSE(cause);
        new_pc_r <= MTVEC;
        MEPC <= current_pc[38:0];
        MTVAL <= val[38:0];
        MSTATUS[`MIE] <= 0;
        MSTATUS[`MPIE] <= MSTATUS[`MIE];
        MSTATUS[`MPP] <= current_privilege;
        current_privilege <= `MACHINE;
    end

    interrupt_pending <= 0;
    use_new_pc <= 1;
    
endtask

task automatic HandleSFENCE();
    do_flush <= 1;
endtask

task automatic HandleECALL();
    DoException(0, {4'b0000, current_privilege} | 6'b001000, 0);
endtask 

task automatic HandleSRET();
    current_privilege <= {1'b0,  MSTATUS[`SPP]};

    MSTATUS[`SPP] <= 0;
    MSTATUS[`SIE] <= MSTATUS[`SPIE];
    MSTATUS[`SPIE] <= 1;

    MSTATUS[`MPRV] <= 0;

    //new_pc_r <= SEPC;
    new_pc_r <= SEPC[38:0];
    use_new_pc <= 1;
endtask

task automatic HandleMRET();
    current_privilege <= MSTATUS[`MPP];

    MSTATUS[`MPV] <= 0;
    MSTATUS[`MPP] <= 0;
    MSTATUS[`MIE] <= MSTATUS[`MPIE];
    MSTATUS[`MPIE] <= 1;

    MSTATUS[`MPRV] <= 0;

    //new_pc_r <= MEPC;
    new_pc_r <= MEPC[38:0];
    use_new_pc <= 1;
endtask
 
task automatic HandleCSRRWI();
    WriteCSRSchd(uimm);
    if(rd != 0) begin
        read_csr <= v;
        write_rd <= 1;   
    end
endtask

task automatic HandleCSRRSI();
    if(uimm != 0)
        WriteCSRSchd(v | uimm);
    read_csr <= v;
    write_rd <= 1; 
endtask

task automatic HandleCSRRCI();
    if(uimm != 0)
        WriteCSRSchd(v & ~uimm);
    read_csr <= v;
    write_rd <= 1; 
endtask

task automatic HandleCSRRW();
    WriteCSRSchd(val1_local);
    if(rd != 0) begin
        read_csr <= v;
        write_rd <= 1;   
    end
endtask

task automatic HandleCSRRS();
    if(rs1 != 0)
        WriteCSRSchd(v | val1_local);
    read_csr <= v;
    write_rd <= 1;   
endtask

task automatic HandleCSRRC();
    if(rs1 != 0)
        WriteCSRSchd(v & ~val1_local);
    read_csr <= v;
    write_rd <= 1;
endtask

task static WriteCSRSchd(input [63:0] inp);
    do_csr_write <= 1;
    csr_w_val <= inp;
endtask

task static WriteCSR(input [63:0] inp);
    if(can_write) begin
        unique case(CSRi)
        MSTATUS_ID: WriteToMSTATUS(inp);
        MTVEC_ID: WriteToMTVEC(inp);
        MIE_ID: WriteMIE(inp);
        MIP_ID: WriteMIP(inp);
        MCOUNTEREN_ID: WriteToMCOUNTEREN(inp);
        MCOUNTINHIBIT_ID: WriteToMCOUNTINHIBIT(inp);
        MEPC_ID: WriteToMEPC(inp);
        MCAUSE_ID: WriteToMCAUSE(inp);
        //FCSR_ID: WriteToFCSR(inp);
        //FRM_ID: WriteToFRM(inp);
        //FFLAGS_ID: WriteToFFALGS(inp);
        MSCRATCH_ID: WriteToMSCRATCH(inp);
        `WRT_CSR(MTVAL)

        SSTATUS_ID: WriteToSSTATUS(inp);
        `WRT_CSR(STVEC)
        `WRT_CSR(SCOUNTEREN)
        `WRT_CSR(SIP)
        `WRT_CSR(SIE)
        `WRT_CSR(SSCRATCH)
        `WRT_CSR(SEPC)
        `WRT_CSR(SCAUSE)
        `WRT_CSR(STVAL)
        `WRT_CSR(SENVCFG)
        `WRT_CSR(SATP)
        `WRT_CSR(MEDELEG)
        `WRT_CSR(MIDELEG)
        `WRT_CSR(MENVCFG)
        `WRT_CSR(STIMECMP)
/*
        `WRT_CSR_ZERO(MHPMCOUNTER3)
        `WRT_CSR_ZERO(MHPMCOUNTER4)
        `WRT_CSR_ZERO(MHPMCOUNTER5)
        `WRT_CSR_ZERO(MHPMCOUNTER6)
        `WRT_CSR_ZERO(MHPMCOUNTER7)
        `WRT_CSR_ZERO(MHPMCOUNTER8)
        `WRT_CSR_ZERO(MHPMCOUNTER9)
        `WRT_CSR_ZERO(MHPMCOUNTER10)
        `WRT_CSR_ZERO(MHPMCOUNTER11)
        `WRT_CSR_ZERO(MHPMCOUNTER12)
        `WRT_CSR_ZERO(MHPMCOUNTER13)
        `WRT_CSR_ZERO(MHPMCOUNTER14)
        `WRT_CSR_ZERO(MHPMCOUNTER15)
        `WRT_CSR_ZERO(MHPMCOUNTER16)
        `WRT_CSR_ZERO(MHPMCOUNTER17)
        `WRT_CSR_ZERO(MHPMCOUNTER18)
        `WRT_CSR_ZERO(MHPMCOUNTER19)
        `WRT_CSR_ZERO(MHPMCOUNTER20)
        `WRT_CSR_ZERO(MHPMCOUNTER21)
        `WRT_CSR_ZERO(MHPMCOUNTER22)
        `WRT_CSR_ZERO(MHPMCOUNTER23)
        `WRT_CSR_ZERO(MHPMCOUNTER24)
        `WRT_CSR_ZERO(MHPMCOUNTER25)
        `WRT_CSR_ZERO(MHPMCOUNTER26)
        `WRT_CSR_ZERO(MHPMCOUNTER27)
        `WRT_CSR_ZERO(MHPMCOUNTER28)
        `WRT_CSR_ZERO(MHPMCOUNTER29)
        `WRT_CSR_ZERO(MHPMCOUNTER30)
        `WRT_CSR_ZERO(MHPMCOUNTER31)

        `WRT_CSR_ZERO(MHPMEVENT3)
        `WRT_CSR_ZERO(MHPMEVENT4)
        `WRT_CSR_ZERO(MHPMEVENT5)
        `WRT_CSR_ZERO(MHPMEVENT6)
        `WRT_CSR_ZERO(MHPMEVENT7)
        `WRT_CSR_ZERO(MHPMEVENT8)
        `WRT_CSR_ZERO(MHPMEVENT9)
        `WRT_CSR_ZERO(MHPMEVENT10)
        `WRT_CSR_ZERO(MHPMEVENT11)
        `WRT_CSR_ZERO(MHPMEVENT12)
        `WRT_CSR_ZERO(MHPMEVENT13)
        `WRT_CSR_ZERO(MHPMEVENT14)
        `WRT_CSR_ZERO(MHPMEVENT15)
        `WRT_CSR_ZERO(MHPMEVENT16)
        `WRT_CSR_ZERO(MHPMEVENT17)
        `WRT_CSR_ZERO(MHPMEVENT18)
        `WRT_CSR_ZERO(MHPMEVENT19)
        `WRT_CSR_ZERO(MHPMEVENT20)
        `WRT_CSR_ZERO(MHPMEVENT21)
        `WRT_CSR_ZERO(MHPMEVENT22)
        `WRT_CSR_ZERO(MHPMEVENT23)
        `WRT_CSR_ZERO(MHPMEVENT24)
        `WRT_CSR_ZERO(MHPMEVENT25)
        `WRT_CSR_ZERO(MHPMEVENT26)
        `WRT_CSR_ZERO(MHPMEVENT27)
        `WRT_CSR_ZERO(MHPMEVENT28)
        `WRT_CSR_ZERO(MHPMEVENT29)
        `WRT_CSR_ZERO(MHPMEVENT30)
        `WRT_CSR_ZERO(MHPMEVENT31)
*/
        default: begin DoException(0, `ILL_INSN, 0); $display("Unknown CSR WRITE index: %x", CSRi); end 
        endcase
    end else begin
        DoException(0, `ILL_INSN, 0);
        $display("NO WRITE CSR index: %x", CSRi);
    end
endtask

task static WriteToMTVAL(input [63:0] inp);
    MTVAL <= inp[38:0];
endtask
task static WriteToMENVCFG(input [63:0] inp);
    MENVCFG[63] <= inp[63];
endtask
task static WriteToMIDELEG(input [63:0] inp); MIDELEG <= inp[10:0]; endtask
task static WriteToMEDELEG(input [63:0] inp); MEDELEG <= inp[18:0]; endtask
task static WriteToMINSTRET(input [63:0] inp); MINSTRET <= inp; endtask
task static WriteToMCOUNTEREN(input [63:0] inp); MCOUNTEREN <= inp; endtask
task static WriteToMCOUNTINHIBIT(input [63:0] inp); endtask
task static WriteToMSCRATCH(input [63:0] inp); MSCRATCH <= inp; endtask
task static WriteToMEPC(input [63:0] inp); MEPC[38:1] <= inp[38:1]; endtask // TODO: update when C extension is implemented
task static WriteToMCAUSE(input [63:0] inp); 
    if(ValidateInterruptID(inp[63], inp[62:0])) begin
        MCAUSE <= {inp[63], inp[4:0]};
        //MCAUSE <= inp;
    end begin
        // TODO: raise exception
    end
endtask
//task static WriteToFCSR(input [63:0] inp); FCSR[7:0] <= inp[7:0]; endtask
//task static WriteToFFALGS(input [63:0] inp); FCSR[4:0] <= inp[4:0]; endtask
//task static WriteToFRM(input [63:0] inp); FCSR[7:5] <= inp[2:0]; endtask


function static bit ValidateInterruptID(input IsInterrupt, input[62:0] ExCode);
    if(IsInterrupt) begin
        return (ExCode[0] && ExCode <= 13);
    end else begin
        return (ExCode < 20 && ExCode != 10 && ExCode != 14 && ExCode != 17);
    end
endfunction


task static WriteToMSTATUS(input [63:0] inp);
    MSTATUS[1] <= inp[1]; // SIE
    MSTATUS[3] <= inp[3]; // MIE
    MSTATUS[24:5] <= inp[24:5];
    MSTATUS[42:32] <= inp[42:32];
    MSTATUS[63] <= inp[63];
endtask

task static WriteToSSTATUS(input [63:0] inp);
    MSTATUS[1] <= inp[1]; // SIE
    MSTATUS[6:5] <= inp[6:5];
    MSTATUS[10:8] <= inp[10:8];
    MSTATUS[16:13] <= inp[16:13];
    MSTATUS[19:18] <= inp[19:18];
    MSTATUS[24:23] <= inp[24:23];
    MSTATUS[33:32] <= inp[33:32];
    MSTATUS[63] <= inp[63];
endtask

task static WriteToMTVEC(input [63:0] inp);
    if(inp[1:0] < 2) begin
        MTVEC[1:0] <= inp[1:0];
    end
    MTVEC[38:2] <= inp[38:2];
endtask

task static WriteToSTVEC(input [63:0] inp);
    if(inp[1:0] < 2) begin
        STVEC[1:0] <= inp[1:0];
    end
    STVEC[38:2] <= inp[38:2];
endtask

task static WriteMIE(input [63:0] inp);
    MIE[1] <= inp[1]; //S - ext
    //MIE[3] <= inp[3]; enable when multicore
    MIE[5] <= inp[5]; //S - ext
    MIE[7] <= inp[7];
    MIE[9] <= inp[9]; //S - ext
    MIE[11] <= inp[11];
endtask

task static WriteMIP(input [63:0] inp);
    MIP[1] <= inp[1]; //S - ext
    MIP[9] <= inp[9]; //S - ext
endtask

task static WriteToSIE(input [63:0] inp);
    MIE[1] <= inp[1];
    MIE[5] <= inp[5];
    MIE[9] <= inp[9];
endtask

task static WriteToSIP(input [63:0] inp);
    MIP[1] <= inp[1];
    MIP[5] <= inp[5];
    MIP[9] <= inp[9];
endtask

task static WriteToSCOUNTEREN(input [63:0] inp);
endtask

task static WriteToSSCRATCH(input [63:0] inp);
    SSCRATCH <= inp;
endtask

task static WriteToSEPC(input [63:0] inp);
    SEPC[38:1] <= inp[38:1];
endtask

// TODO: validate inp
task static WriteToSCAUSE(input [63:0] inp);
    SCAUSE <= {inp[63], inp[4:0]};
endtask

task static WriteToSTVAL(input [63:0] inp);
    STVAL <= inp[38:0];
endtask

task static WriteToSENVCFG(input [63:0] inp);
    SENVCFG[7:0] <= inp[7:0];
    SENVCFG[33:32] <= inp[33:32];
endtask

task static WriteToSATP(input [63:0] inp);
    if(inp[63:60] == 0 || inp[63:60] == 8) begin
        SATP[63:60] <= inp[63:60];
    end
    SATP[43:0] <= inp[43:0];
    SATP_update <= 1;
endtask

task static WriteToSTIMECMP(input [63:0] inp);
    STIMECMP <= inp;
    MIP[`STIP] <= 0;
endtask

task static ReadCSR();
if(can_read) begin
    unique case(CSRi)
    //`RET_CSR(MISA)
    `RET_CSR_SHADOW(MISA, MISA_v)
    `RET_CSR_SHADOW(MVENDORID, 64'b0)
    `RET_CSR_SHADOW(MARCHID, 64'b0)
    `RET_CSR(MSTATUS)
    `RET_CSR_SHADOW(MTVEC, {{25{MTVEC[38]}}, MTVEC})
    `RET_CSR_SHADOW(MEDELEG, {45'b0, MEDELEG})
    `RET_CSR_SHADOW(MIDELEG, {53'b0, MIDELEG})
    `RET_CSR(MIP)
    `RET_CSR(MIE)
    `RET_CSR_SHADOW(MCYCLE, MTIME)
    `RET_CSR(MINSTRET)
    `RET_CSR_SHADOW(MCOUNTEREN, {32'b0, MCOUNTEREN[31:0]})
    `RET_CSR_SHADOW(MCOUNTINHIBIT, 64'b0)
    `RET_CSR(MSCRATCH)
    `RET_CSR_SHADOW(MEPC, {{25{MEPC[38]}}, MEPC})
    `RET_CSR_SHADOW(MCAUSE, {MCAUSE[5], 58'b0, MCAUSE[4:0]})
    `RET_CSR_SHADOW(MTVAL, {{25{MTVAL[38]}}, MTVAL})
    `RET_CSR_SHADOW(MCONFIGPTR, 64'b0)
    `RET_CSR(MENVCFG)
    //`RET_CSR(FCSR)
    `RET_CSR_SHADOW(MHARTID, 64'b0)
    `RET_CSR_SHADOW(MIMPID, 64'b0)

    `RET_CSR_SHADOW(STVEC, {{25{STVEC[38]}}, STVEC})
    `RET_CSR_SHADOW(SIP, MIP) // TODO: zero M mode fields
    `RET_CSR_SHADOW(SIE, MIE) // TODO: zero M mode fields
    `RET_CSR_SHADOW(SCOUNTEREN, {32'b0, SCOUNTEREN[31:0]})
    `RET_CSR(SSCRATCH)
    `RET_CSR_SHADOW(SEPC, {{25{SEPC[38]}}, SEPC})
    `RET_CSR_SHADOW(SCAUSE, {SCAUSE[5], 58'b0, SCAUSE[4:0]})
    `RET_CSR_SHADOW(STVAL, {{25{STVAL[38]}}, STVAL})
    `RET_CSR(SENVCFG)
    `RET_CSR(SATP)
    `RET_CSR(STIMECMP)

    `RET_CSR_SHADOW(TIME, MTIME)
    `RET_CSR_SHADOW(CYCLE, MTIME)
    `RET_CSR_SHADOW(INSTRET, MINSTRET)
/*
    `RET_CSR_SHADOW(MHPMCOUNTER3,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER4,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER5,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER6,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER7,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER8,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER9,  0)
    `RET_CSR_SHADOW(MHPMCOUNTER10, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER11, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER12, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER13, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER14, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER15, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER16, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER17, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER18, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER19, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER20, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER21, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER22, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER23, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER24, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER25, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER26, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER27, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER28, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER29, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER30, 0)
    `RET_CSR_SHADOW(MHPMCOUNTER31, 0)

    `RET_CSR_SHADOW(MHPMEVENT3,  0)
    `RET_CSR_SHADOW(MHPMEVENT4,  0)
    `RET_CSR_SHADOW(MHPMEVENT5,  0)
    `RET_CSR_SHADOW(MHPMEVENT6,  0)
    `RET_CSR_SHADOW(MHPMEVENT7,  0)
    `RET_CSR_SHADOW(MHPMEVENT8,  0)
    `RET_CSR_SHADOW(MHPMEVENT9,  0)
    `RET_CSR_SHADOW(MHPMEVENT10, 0)
    `RET_CSR_SHADOW(MHPMEVENT11, 0)
    `RET_CSR_SHADOW(MHPMEVENT12, 0)
    `RET_CSR_SHADOW(MHPMEVENT13, 0)
    `RET_CSR_SHADOW(MHPMEVENT14, 0)
    `RET_CSR_SHADOW(MHPMEVENT15, 0)
    `RET_CSR_SHADOW(MHPMEVENT16, 0)
    `RET_CSR_SHADOW(MHPMEVENT17, 0)
    `RET_CSR_SHADOW(MHPMEVENT18, 0)
    `RET_CSR_SHADOW(MHPMEVENT19, 0)
    `RET_CSR_SHADOW(MHPMEVENT20, 0)
    `RET_CSR_SHADOW(MHPMEVENT21, 0)
    `RET_CSR_SHADOW(MHPMEVENT22, 0)
    `RET_CSR_SHADOW(MHPMEVENT23, 0)
    `RET_CSR_SHADOW(MHPMEVENT24, 0)
    `RET_CSR_SHADOW(MHPMEVENT25, 0)
    `RET_CSR_SHADOW(MHPMEVENT26, 0)
    `RET_CSR_SHADOW(MHPMEVENT27, 0)
    `RET_CSR_SHADOW(MHPMEVENT28, 0)
    `RET_CSR_SHADOW(MHPMEVENT29, 0)
    `RET_CSR_SHADOW(MHPMEVENT30, 0)
    `RET_CSR_SHADOW(MHPMEVENT31, 0)
*/
   // FFLAGS_ID: v <= {{59{1'b0}} ,FCSR[4:0]};
   // FRM_ID: v <=  {{57{1'b0}}, FCSR[7:5], {4{1'b0}}};

    SSTATUS_ID: v <=  {MSTATUS[63], {29{1'b0}}, MSTATUS[33:0]};
    default: begin DoException(0, `ILL_INSN, 0); v <= 0; $display("Unknown CSR READ index: %x", CSRi);  end // throw some kind of exception or error???
    endcase
end else begin
    DoException(0, `ILL_INSN, 0);
    v <=  0;
    $display("NO READ CSR index: %x, rpvlg: %h", CSRi, current_privilege);
    //$finish();
end
endtask

task static SetupCSRs();
    current_privilege <= 3;
    use_new_pc <= 0;

    SATP_update <= 0;
    do_flush <= 0;
    read_csr <= 0;
    done <= 0;
    write_rd <= 0;
    interrupt_pending <= 0;

    // MISA <= 0;
    
    //MISA[63:62] <= 2;
   // MISA[0] <= 1; // A
    //MISA[8] <= 1; // I
    //MISA[12] <= 1; // M
    //MISA[18] <= 1; // Supervisor
    //MISA[2] <= 1; // C
    //MISA[20] <= 1; // U

    MTIME <= 0;
    MTIMECMP <= 64'hFFFF_FFFF_FFFF_FFFF;
    STIMECMP <= 64'hFFFF_FFFF_FFFF_FFFF;

    MINSTRET <= 0;
    MIDELEG <= 0;
    MEDELEG <= 0;
    MTVEC <= 0;
    MIP <= 0;
    MIE <= 0;
    MCOUNTEREN <= 0;
    //MCOUNTINHIBIT <= 0;
    MSCRATCH <= 0;
    MEPC <= 0;
    MCAUSE <= 0;
    MTVAL <= 0;

    SCOUNTEREN <= 0;
    SEPC <= 0;
    SENVCFG <= 0;
    STVAL <= 0;
    SATP <= 0;
endtask

endmodule
