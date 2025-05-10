reg [63:0] ControlStatusRegisters [4096];

task automatic ReadCSR(input reg [11:0] addr, output reg [63:0] res);
// TODO: check privlage
res <= ControlStatusRegisters[addr];
endtask
