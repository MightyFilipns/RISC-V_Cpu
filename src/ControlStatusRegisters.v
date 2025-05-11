reg [63:0] ControlStatusRegisters [4096];

reg [1:0] CurrentPrivilege = 'b11;

task automatic ReadCSR(input reg [11:0] addr, output reg [63:0] res);
if(CurrentPrivilege >= addr[9:8])
    res <= ControlStatusRegisters[addr]; // TODO: speical handling for some regs that are subsets of other CSRs
else
    res <= 0; // TODO: raise illegal insn exception
endtask

task automatic WriteCSR(input reg[11:0] addr, input reg [63:0] NewVal);
if(CurrentPrivilege >= addr[9:8])
   ControlStatusRegisters[addr] <= NewVal; // TODO: speical handling for some regs that are subsets of other CSRs
endtask

