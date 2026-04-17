module CSR_Handler(clock, val1, current_insn, illegal_insn, clear_illegal, reset, current_privilege, insn_retired, read_csr, write_rd, done, new_pc, current_pc, use_new_pc);
`include "Defines.v"
input wire clock;
input wire [63:0] val1;
input wire [31 : 0] current_insn;
output reg illegal_insn;
input wire clear_illegal;
input wire reset;
input wire [1 : 0] current_privilege;
input wire insn_retired;
output reg [`REGLEN : 0] read_csr;
output reg done;
output reg write_rd;
input wire[63:0] current_pc;
output reg[63:0] new_pc;
output reg use_new_pc;

reg[63:0] val1_local = 0;
reg[2:0] f3 = 0; //current_insn[14:12];
reg[63:0] uimm = 0;//{{58{1'b0}}, current_insn[20:15]};
wire[4:0] rs1 = current_insn[19:15];
wire[4:0] rd = current_insn[11:7];

`define DEF_CSR(name, ID) reg [`REGLEN:0] name; localparam name``_ID = ID;
`define RET_CSR(name) name``_ID: return name;

// TODO: add mem mapped CSR mtime and mtimecmp

// U mode CSRS
`DEF_CSR(FCSR, 'h003)
localparam CYCLE_ID = 'hC00;
localparam FRM_ID = 'hC02;
localparam FFLAGS_ID = 'hC01;

// M mode CSRs
`DEF_CSR(MISA, 'h301)
`DEF_CSR(MVENDORID, 'hF11)
`DEF_CSR(MARCHID, 'hF12)
`DEF_CSR(MIMPID, 'hF13)
`DEF_CSR(MHARTID, 'hF14)
`DEF_CSR(MSTATUS, 'h300)
`DEF_CSR(MTVEC, 'h305)
`DEF_CSR(MEDELEG, 'h302)
`DEF_CSR(MIDELEG, 'h303)
`DEF_CSR(MIP, 'h344)
`DEF_CSR(MIE, 'h304)
`DEF_CSR(MCYCLE, 'h304)
`DEF_CSR(MINSTRET, 'h304)
`DEF_CSR(MCOUNTEREN, 'h306)
`DEF_CSR(MCOUNTINHIBIT, 'h320)
`DEF_CSR(MSCRATCH, 'h340)
`DEF_CSR(MEPC, 'h341)
`DEF_CSR(MCAUSE, 'h342)
`DEF_CSR(MTVAL, 'h343)
`DEF_CSR(MCONFIGPTR, 'hF15)
`DEF_CSR(MENVCFG, 'h30A)

reg [11 : 0] CSRi = 0; 

wire read_only_reg = CSRi[11:10] == 2'b11;
wire [1:0] min_privlg = CSRi[9:8];

wire [11:0] f12 = current_insn[31:20];

reg can_write = 0;

typedef enum bit[3:0]
{
    Idle,
    Reset,
    Decode,
    CSR_Handle,
    ECALL_Handle
} csr_decode_state;

csr_decode_state state = Idle;

reg inited = 0;

always @(posedge clock) begin
    MCYCLE <= MCYCLE + 1;
    if(done)
        done <= 0;
    if(insn_retired)
        MINSTRET <= MINSTRET + 1;
    if(clear_illegal) begin
        illegal_insn <= 0;
        use_new_pc <= 0;
    end
    if(reset) 
        state <= Reset;
    case(state)
        Idle: begin end
        Reset: begin
            if(current_insn[6:0] == `SYSTEM) begin
                state <= Decode;
                f3 <= current_insn[14:12];
                CSRi <= current_insn[31 : 20];
                val1_local <= val1;
            end else begin
                state <= Idle;
                illegal_insn <= 1;
            end
        end
        Decode: HandleSYSTEM();
        CSR_Handle: HandleCSR();
        ECALL_Handle: HandleSYSTEM_SPECIAL();
        default: begin end
    endcase
    if(!inited) begin
        SetupCSRs();
        inited <= 1;
    end
end

task static HandleSYSTEM();
    if(f3 == `ECALL_EBREAK) begin
        state <= ECALL_Handle;
    end else begin
        v <= ReadCSR();
        state <= CSR_Handle;
        // TODO: handle invalid f3 values
    end
    can_write <= !read_only_reg && current_privilege >= min_privlg;
endtask

reg[63:0] v = 0;

task automatic HandleCSR();
    unique case(f3)
    `CSRRW: HandleCSRRW();
    `CSRRC: HandleCSRRC();
    `CSRRS: HandleCSRRS();
    `CSRRWI: HandleCSRRWI();
    `CSRRCI: HandleCSRRCI();
    `CSRRSI: HandleCSRRSI();
    endcase
    done <= 1;
    state <= Idle;
endtask

task static HandleSYSTEM_SPECIAL();
    unique case(f12)
    `MRET: HandleMRET();
    `ECALL: HandleECALL();
    endcase

    state <= Idle;
    done <= 1; // TODO: dont set when and exception was thrown
endtask

task automatic HandleECALL();
    // TODO: handle vectored mode
    // TODO: check mdelegate
    WriteToMCAUSE(11); // hardcode to M mode call
    new_pc <= MTVEC;
    use_new_pc <= 1;
endtask 

task automatic HandleMRET();
    // TODO: set CSRs properly
    new_pc <= MEPC;
    use_new_pc <= 1;
endtask

task automatic HandleCSRRWI();
    WriteCSR(uimm);
    if(rd != 0) begin
        read_csr <= v;
        write_rd <= 1;   
    end
endtask

task automatic HandleCSRRSI();
    if(uimm != 0)
        WriteCSR(v | uimm);
    read_csr <= v;
    write_rd <= 1; 
endtask

task automatic HandleCSRRCI();
    if(uimm != 0)
        WriteCSR(v & ~uimm);
    read_csr <= v;
    write_rd <= 1; 
endtask

task automatic HandleCSRRW();
    WriteCSR(val1_local);
    if(rd != 0) begin
        read_csr <= v;
        write_rd <= 1;   
    end
endtask

task automatic HandleCSRRS();
    if(rs1 != 0)
        WriteCSR(v | val1_local);
    read_csr <= v;
    write_rd <= 1;   
endtask

task automatic HandleCSRRC();
    if(rs1 != 0)
        WriteCSR(v & ~val1_local);
    read_csr <= v;
    write_rd <= 1;
endtask

task static WriteCSR(input [63:0] inp);
    if(can_write) begin
        unique case(CSRi)
        MSTATUS_ID: WriteToSTATUS(inp);
        MTVEC_ID: WriteToMTVEC(inp);
        MIE_ID: WriteMIE(inp);
        MIP_ID: WriteMIP(inp);
        MCOUNTEREN_ID: WriteToMCOUNTEREN(inp);
        MCOUNTINHIBIT_ID: WriteToMCOUNTINHIBIT(inp);
        MEPC_ID: WriteToMEPC(inp);
        MCAUSE_ID: WriteToMCAUSE(inp);
        FCSR_ID: WriteToFCSR(inp);
        FRM_ID: WriteToFRM(inp);
        FFLAGS_ID: WriteToFFALGS(inp);
        MSCRATCH_ID: WriteToMSCRATCH(inp);
        // TODO: MENVCFG for U mode
        default: begin end //$display("Unhandled CSR index: %x", CSRi);
        endcase
    end
endtask

task static WriteToMCYCLE(input [63:0] inp); MCYCLE <= inp; endtask
task static WriteToMINSTRET(input [63:0] inp); MINSTRET <= inp; endtask
task static WriteToMCOUNTEREN(input [63:0] inp); MCOUNTEREN <= inp; endtask
task static WriteToMCOUNTINHIBIT(input [63:0] inp); MCOUNTINHIBIT <= inp; endtask
task static WriteToMSCRATCH(input [63:0] inp); MSCRATCH <= inp; endtask
task static WriteToMEPC(input [63:0] inp); MEPC[63:1] <= inp[63:1]; endtask // TODO: update when C extension is implemented
task static WriteToMCAUSE(input [63:0] inp); 
    if(ValidateInterruptID(inp[63], inp[62:0])) begin
        MCAUSE <= inp;
    end begin
        // TODO: raise exception
    end
endtask
task static WriteToFCSR(input [63:0] inp); FCSR[7:0] <= inp[7:0]; endtask
task static WriteToFFALGS(input [63:0] inp); FCSR[4:0] <= inp[4:0]; endtask
task static WriteToFRM(input [63:0] inp); FCSR[7:5] <= inp[2:0]; endtask


function static bit ValidateInterruptID(input IsInterrupt, input[62:0] ExCode);
    if(IsInterrupt) begin
        return (ExCode[0] && ExCode <= 13);
    end else begin
        return (ExCode < 20 && ExCode != 10 && ExCode != 14 && ExCode != 17);
    end
endfunction


task static WriteToSTATUS(input [63:0] inp);
    MSTATUS[1] <= inp[1]; // SIE
    MSTATUS[3] <= inp[3]; // MIE
    MSTATUS[24:5] <= inp[24:5];
    MSTATUS[42:32] <= inp[42:32];
    MSTATUS[63] <= inp[63];
endtask

task static WriteToMTVEC(input [63:0] inp);
    if(inp[1:0] < 2) begin
        MTVEC[1:0] <= inp[1:0];
    end
    MTVEC[63:2] <= inp[63:2];
endtask

task static WriteMIE(input [63:0] inp);
    // MIE[1] <= inp[1]; S - ext
    //MIE[3] <= inp[3]; enable when multicore
    // MIE[5] <= inp[5]; S - ext
    // MIE[9] <= inp[9]; S - ext
    // MIE[13] <= inp[13];
endtask

task static WriteMIP(input [63:0] inp);
    // MIE[1] <= inp[1]; S - ext
    //MIE[3] <= inp[3]; enable when multicore
    // MIE[5] <= inp[5]; S - ext
    // MIE[9] <= inp[9]; S - ext
    // MIE[13] <= inp[13];
endtask


function bit[`REGLEN : 0] ReadCSR();
if(current_privilege >= min_privlg) begin
    unique case(CSRi)
    MISA_ID: return MISA;
    MVENDORID_ID: return MVENDORID;
    MARCHID_ID: return MARCHID;
    MSTATUS_ID: return MSTATUS;
    MTVEC_ID: return MTVEC;
    MEDELEG_ID: return MEDELEG;
    MIDELEG_ID: return MIDELEG;
    MIP_ID: return MIP;
    MIE_ID: return MIE;
    MCYCLE_ID: return MCYCLE;
    MINSTRET_ID: return MINSTRET;
    `RET_CSR(MCOUNTEREN)
    `RET_CSR(MCOUNTINHIBIT)
    `RET_CSR(MSCRATCH)
    `RET_CSR(MEPC)
    `RET_CSR(MCAUSE)
    `RET_CSR(MTVAL)
    `RET_CSR(MCONFIGPTR)
    `RET_CSR(MENVCFG)
    `RET_CSR(FCSR)
    `RET_CSR(MHARTID)
    FFLAGS_ID: return {{59{1'b0}} ,FCSR[4:0]};
    FRM_ID: return {{57{1'b0}}, FCSR[7:5], {4{1'b0}}};
    // TODO: handle HW perf counters
    default: return 69; // throw some kind of exception or error???
    endcase
end
endfunction

task static SetupCSRs();
    MISA <= 0;
    MISA[8] <= 1; // I
    MISA[12] <= 1; // M
    MIMPID <= 0;
    MSTATUS <= 0;
    MVENDORID <= 0;
    MARCHID <= 0;
    MHARTID <= 0;
    MCYCLE <= 0;
    MINSTRET <= 0;
    MIDELEG <= 0;
    MEDELEG <= 0;
    MTVEC <= 0;
    MIP <= 0;
    MIE <= 0;
    MCOUNTEREN <= 0;
    MCOUNTINHIBIT <= 0;
    MSCRATCH <= 0;
    MEPC <= 0;
    MCAUSE <= 0;
    MTVAL <= 0;
    MCONFIGPTR <= 0;
    MENVCFG <= 0;
    FCSR <= 0;
endtask

endmodule
