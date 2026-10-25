// ALU hardcoded to 64bits

module CPU_ALU(clk, val1, val2, val1_signed, val2_signed, outval, operation, done, reset, return_32bit, return_high_bits);
`ifdef VERILATOR
    `include "Defines.v"
`else
    `include "../Defines.v"
`endif

input wire clk;
input wire [63:0] val1;
input wire [63:0] val2;
input wire val1_signed;
input wire val2_signed;
input wire[3 : 0] operation;
input wire return_high_bits;
input wire reset;
input wire return_32bit;
output reg[`REGLEN : 0] outval;
output reg done;

// redo
reg is_result_negative;

wire is_signed_res = val1_signed & val2_signed;
wire [63:0] mask32bit = return_32bit ? 64'h0000_0000_FFFF_FFFF : 64'hFFFF_FFFF_FFFF_FFFF;

reg[63:0] unsigned_val1 = 0;
reg[63:0] unsigned_val2 = 0;

reg[127:0] unsigned_result = 0;

reg special_case; // Should the value be converted in Finalize stage

typedef enum bit[3 : 0]
{
    OpMul,
    OpDiv,
    OpMod,
    OpShiftRight,
    OpShiftRightArthimetic,
    OpShiftLeft,
    OpAdd,
    OpSub,
    OpSetLessThan,
    OpSetLessThanUnsigned,
    OpAnd,
    OpOr,
    OpXor
} alu_op_mode_e;

typedef enum bit[1 : 0]
{
    Idle,
    Init,
    Calculate,
    Finalize
} alu_calc_state_e;

alu_calc_state_e state = Idle;

reg [63:0] sh_inp1 = 0;
reg [5:0] sh_amt = 0;

//wire [5:0] bit_toselect = return_32bit ? 31 : 63;

wire sel1 = return_32bit ? val1[31] : val1[63];
wire sel2 = return_32bit ? val2[31] : val2[63];

wire        neg     = is_result_negative && !special_case;
wire        lo_zero = (unsigned_result[63:0] == 0);
wire [63:0] sel     = return_high_bits ? unsigned_result[127:64] : unsigned_result[63:0];
wire        neg_cin = neg & (~return_high_bits | lo_zero);
wire [63:0] out_next = (sel ^ {64{neg}}) + neg_cin;

wire c1 = val1_signed & (return_32bit ? val1[31] : val1[63]);
wire c2 = val2_signed & (return_32bit ? val2[31] : val2[63]);

always @(posedge clk) begin
    if(done)
        done <= 0;
    if(reset) begin
        state <= Init;
    end
    unique case(state)
    Idle: begin /* Do nothing */ end
    Init: begin
        unsigned_val1 <= ((val1 ^ {64{c1}}) & mask32bit) + c1;
        unsigned_val2 <= ((val2 ^ {64{c2}}) & mask32bit) + c2;
        special_case <= 0;
        state <= Calculate;
    end
    Calculate: begin
        if(is_signed_res) begin
            DetermineSign();
        end else begin
            is_result_negative <= (operation == OpMul) && val1_signed && val1[63];
        end
        unique case(operation)
            OpMul:                  MUL();
            OpDiv:                  DIV_MOD(0);
            OpMod:                  DIV_MOD(1);
            OpShiftRight,
            OpShiftLeft,
            OpShiftRightArthimetic: LogicShifter(operation == OpShiftLeft, operation == OpShiftRightArthimetic);
            OpAdd:                  unsigned_result[63:0]  <= ADD();
            OpSub:                  unsigned_result[63:0]  <= ADD();
            OpSetLessThan:          unsigned_result[63:0]  <= SLT();
            OpSetLessThanUnsigned:  unsigned_result[63:0]  <= SLTU();
            OpAnd:                  unsigned_result[63:0]  <= AND();
            OpOr:                   unsigned_result[63:0]  <= OR();
            OpXor:                  unsigned_result[63:0]  <= XOR();
            default: `UNREACHABLE
        endcase
        if(operation != OpMul && operation != OpDiv && operation != OpMod && operation != OpShiftRight && operation != OpShiftLeft && operation != OpShiftRightArthimetic) begin
              state <= Finalize;  
        end
    end
    Finalize: begin
        outval <= out_next;
        done <= 1;
        state <= Idle;
    end
    endcase
end

wire do_sub = (operation != OpAdd);
wire [64:0] sum = {1'b0,val1} + {1'b0, val2 ^ {64{do_sub}}} + do_sub;
wire [63:0] add_res = sum[63:0];
wire sltu = ~sum[64];
wire slt  = (val1[63] ^ val2[63]) ? val1[63] : sum[63];

typedef enum bit[2 : 0]
{
    Idle_shifter,
    St0,
    St1,
    St2
} shifter_state_e;

shifter_state_e sh_state = St0;

reg[63:0] pre;
reg[63:0] res;
reg fill_bit = 0;

task automatic LogicShifter(input is_left, input arth);
    logic [63:0] in;
    logic [63:0] res2;
    logic [63:0] s0, s1, s2, s3, s4;

    case(sh_state)
        Idle_shifter: begin end
        St0: begin
            // 32-bit extend + left-shift reversal in one step
            in = return_32bit ? {arth ? {32{unsigned_val1[31]}} : 32'b0, unsigned_val1[31:0]}
                              : unsigned_val1;
            for (integer i = 0; i < 64; i = i + 1)
                pre[i] <= is_left ? in[63-i] : in[i];

            sh_amt <= return_32bit ? {1'b0, unsigned_val2[4:0]} : unsigned_val2[5:0];
            fill_bit <= arth ? (return_32bit ? unsigned_val1[31] : unsigned_val1[63]) : 1'b0;
            sh_state <= St1;
        end
        St1: begin
            s0 = sh_amt[0] ? {{1{fill_bit}},  pre[63:1]}  : pre;
            s1 = sh_amt[1] ? {{2{fill_bit}},  s0[63:2]}   : s0;
            s2 = sh_amt[2] ? {{4{fill_bit}},  s1[63:4]}   : s1;
            s3 = sh_amt[3] ? {{8{fill_bit}},  s2[63:8]}   : s2;
            s4 = sh_amt[4] ? {{16{fill_bit}}, s3[63:16]}  : s3;
            res <= sh_amt[5] ? {{32{fill_bit}}, s4[63:32]} : s4;
            sh_state <= St2;
        end
        St2: begin
            for (integer i = 0; i < 64; i = i + 1)
                res2[i] = is_left ? res[63-i] : res[i];
            unsigned_result[63:0] <= res2;
            sh_state <= St0;
            state <= Finalize;
        end
        default: `UNREACHABLE
    endcase
endtask

typedef enum bit[1 : 0]
{
    Idle_mult,
    mul_St1,
    mul_St2
} mult_state_e;

mult_state_e mul_state = mul_St1;

reg [127:0] mult_temp;
task automatic MUL();
    case(mul_state)
        Idle_mult: begin end
        mul_St1: begin
            mult_temp <= $unsigned(unsigned_val1) * $unsigned(unsigned_val2);
            mul_state <= mul_St2;
        end
        mul_St2: begin
            unsigned_result <= mult_temp;
            mul_state <= mul_St1;
            state <= Finalize;
        end
        default: `UNREACHABLE
    endcase
endtask

typedef enum bit[2 : 0]
{
    Idle_div,
    div_St0,
    div_St1,
    div_St2,
    div_St3
} div_state_e;

div_state_e div_state = div_St0;

reg flag1;

reg [64:0] div_R;     // partial remainder, 65 bits
reg [63:0] div_Q;     // starts as dividend, quotient bits shift in
reg [64:0] div_D;     // divisor, zero-extended
reg [6:0]  cnt;

wire [64:0] shifted = {div_R[63:0], div_Q[63]};

wire        div_fix = (div_state == div_St3);
wire [64:0] div_A   = div_fix ? div_R : shifted;
wire        div_sub = ~div_R[64] & ~div_fix;
wire [64:0] R_next  = div_A + (div_D ^ {65{div_sub}}) + div_sub;

task automatic DIV_MOD(input do_mod);
    reg do_div = 0;
    case(div_state)
        Idle_div: begin end
        div_St0: begin
            div_state <= div_St1;
            flag1 <= unsigned_val2[63:0] == 0;
        end
        div_St1: begin
            if(flag1) begin
                if(do_mod) begin
                    unsigned_result[63:0] <= val1;
                end else begin
                    unsigned_result[63:0] <= 64'hFF_FF_FF_FF_FF_FF_FF_FF;
                end
                do_div = 1;
                special_case <= 1;
                state <= Finalize;
                div_state <= div_St0;
            end
            if(!do_div) begin
                div_state <= div_St2;
                div_R <= 0;
                div_Q <= unsigned_val1;
                div_D <= {1'b0, unsigned_val2};
                cnt <= 64;
            end
        end
        div_St2: begin
            div_R   <= R_next;
            div_Q   <= {div_Q[62:0], ~R_next[64]};   // quotient bit = 1 when remainder >= 0
            cnt <= cnt - 1;
            if (cnt == 1) div_state <= div_St3;
        end
        div_St3: begin
            unsigned_result[63:0] <= do_mod ? (div_R[64] ? R_next[63:0] : div_R[63:0]) : div_Q;
            state <= Finalize;
            div_state <= div_St0;
        end
        default: `UNREACHABLE
    endcase
endtask

function automatic [63:0] ADD();
    return add_res;
endfunction
function automatic [63:0] SLT();
    return {{63{1'b0}}, slt};
endfunction

function automatic [63:0] SLTU();
    return {{63{1'b0}}, sltu};
endfunction

function automatic [63:0] AND();
    return val1 & val2;
endfunction

function automatic [63:0] OR();
    return val1 | val2;
endfunction

function automatic [63:0] XOR();
    return val1 ^ val2;
endfunction


// Assumes is_signed_res == 1
function void DetermineSign;
unique case(operation)
    OpMul: is_result_negative <= sel1 ^ sel2;
    OpDiv: is_result_negative <= sel1 ^ sel2;
    OpMod: is_result_negative <= sel1;
    default: is_result_negative <= 0;
endcase
endfunction

endmodule
