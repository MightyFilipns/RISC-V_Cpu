module UART(
input wire clock,
input wire rx,
output reg tx,
input wire reset,
input wire[7:0] to_send,
input wire input_valid,

output reg[7:0] recieve,
output reg recv_data_ready,

output wire can_send
);

`ifdef VERILATOR
parameter QUICK_TRANS = 1;
`else
parameter QUICK_TRANS = 0;
`endif

parameter [9:0] CYCLES_PER_BIT = 10'(100_000_000/115200);

reg[9:0] cntr;
reg is_sending = 0;
reg[3:0] current_bit;

reg[7:0] data_to_send;

(* mark_debug = "true" *)reg[7:0] data_recv;
(* mark_debug = "true" *) reg[9:0] recv_cntr;
(* mark_debug = "true" *) reg recieving;
(* mark_debug = "true" *)
reg[3:0] recv_current_bit;

assign can_send = !is_sending;

(* ASYNC_REG = "true" *)
reg rx1 = 1;
(* ASYNC_REG = "true" *)
reg rx2 = 1;

(* mark_debug = "true" *) 
wire rx3 = rx2;

always_ff @(posedge clock) begin
    if (!reset) begin
        cntr <= 0;
        is_sending <= 0;
        current_bit <= 0;
        tx <= 1;
        recv_cntr <= 0;
        recieving <= 0;
        recv_data_ready <= 0;
        recv_current_bit <= 0;
    end
    if (input_valid && !is_sending) begin
        is_sending <= 1;
        data_to_send <= to_send;
    end
    else begin
        if (is_sending) begin
            if (cntr >= CYCLES_PER_BIT - 1'b1) begin
                DoSending();
                cntr <= 0;
            end else begin
                cntr <= cntr + 1;
            end
        end

        if (recv_cntr >= CYCLES_PER_BIT - 1'b1) begin
            DoRecieve();
            recv_cntr <= 0;
        end else begin
            recv_cntr <= recv_cntr + 1;
        end
        
        if (!rx2 && !recieving) begin
            recieving <= 1;
            recv_cntr <= CYCLES_PER_BIT / 2;
        end
    end

    rx1 <= rx;
    rx2 <= rx1;
end

task automatic DoRecieve();
    if (recieving) begin
        if (recv_current_bit == 0) begin
            recv_current_bit <= 1;
            recv_data_ready <= 0;
        end
        if (recv_current_bit >= 1 && recv_current_bit <= 8) begin
            data_recv[recv_current_bit - 1] <= rx2;
            recv_current_bit <= recv_current_bit + 1;
        end else if (recv_current_bit == 9) begin
            recv_current_bit <= 0;
            recieving <= 0;
            recieve <= data_recv;
            recv_data_ready <= 1;
        end
    end

endtask

task automatic DoSending();
    // Start bit?
    if (current_bit == 0) begin
        tx <= 0;
        current_bit <= 1;
    end
    if (current_bit >= 1 && current_bit <= 8) begin
        tx <= data_to_send[current_bit - 1];
        current_bit <= current_bit + 1;
    end else if (current_bit == 9) begin
        tx <= 1;
        current_bit <= 0;
        is_sending <= 0;
    end

    if(QUICK_TRANS) begin
        tx <= 1;
        current_bit <= 0;
        is_sending <= 0;
    end

endtask

endmodule
