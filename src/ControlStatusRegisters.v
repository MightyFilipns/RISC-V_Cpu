`include "CSRDefines.v"
//reg [63:0] ControlStatusRegisters [4096];
reg [1:0] CurrentPrivilege = 'b11;

`define CSRR reg[63:0]
`define CSR_READ(id, rg) id: begin res <= rg; end
`define CSR_READ_PS(id, rg, part_sel1, CSR_ps) id: begin res[part_sel1] <= rg[CSR_ps]; end

`CSRR FCSR;
`CSRR MSTATUS;

task automatic ReadCSR(input reg [11:0] addr, output reg [63:0] res);
if(CurrentPrivilege >= addr[9:8])
    unique case(addr)
    `CSR_READ(`CSR_FCSR, FCSR)
    `CSR_READ_PS(`CSR_FRM, FCSR, 2:0, 7:5)
    `CSR_READ_PS(`CSR_FFLAGS, FCSR, 3:0, 3:0)
    endcase
    //res <= ControlStatusRegisters[addr]; // TODO: speical handling for some regs that are subsets of other CSRs
else
    res <= 0; // TODO: raise illegal insn exception
endtask

task automatic WriteCSR(input reg [11:0] addr, input reg [63:0] NewVal);
if(CurrentPrivilege >= addr[9:8] && addr[11:10] != 'b11)
    FCSR <= 0;
   // ControlStatusRegisters[addr] <= NewVal; // TODO: speical handling for some regs that are subsets of other CSRs
endtask
