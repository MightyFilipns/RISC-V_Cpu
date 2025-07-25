`define FLEN 32
`define FREG_LEN FLEN - 1
`include "Defines.v"

reg [`FLEN:0] FP_Regs [32];

task ExecuteFP_LOAD();

endtask

task ExecuteFP_STORE();

endtask

task ExecuteFP_OP();
// unique case(ris_funct7)
// `FADDS: begin

// end
// endcase
endtask


function void SetNX(reg val);
begin
    FCSR[0] = val;
end
endfunction

function void SetUF(reg val);
begin
    FCSR[1] = val;
end
endfunction

function void SetOF(reg val);
begin
    FCSR[2] = val;
end
endfunction

function void SetDZ(reg val);
begin
    FCSR[3] = val;
end
endfunction

function void SetNV(reg val);
begin
    FCSR[4] = val;
end
endfunction

function void SetRoundMode(reg[2:0] val);
begin
    FCSR[7:5] = val;
end
endfunction

