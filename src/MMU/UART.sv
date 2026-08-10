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

parameter [9:0] CYCLES_PER_BIT = 10'(80_000_000/115200);

reg[9:0] cntr;
reg is_sending;
reg[3:0] current_bit;

reg[7:0] data_to_send;

reg[7:0] data_recv;
reg[9:0] recv_cntr;
reg recieving;
reg[3:0] recv_current_bit;

assign can_send = !is_sending;

always_ff @(posedge clock) begin
    if (!reset) begin
        cntr <= 0;
        is_sending <= 0;
        current_bit <= 0;
        tx <= 1;
        recv_cntr <= 0;
        recieving <= 0;
        recv_data_ready <= 0;
    end
    if (input_valid) begin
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
        if (!rx && !recieving) begin
            recieving <= 1;
            recv_cntr <= CYCLES_PER_BIT >> 1;
        end

        if (recv_cntr >= CYCLES_PER_BIT - 1'b1) begin
            DoRecieve();
            recv_cntr <= 0;
        end else begin
            recv_cntr <= recv_cntr + 1;
        end
    end

end

task automatic DoRecieve();
    if (recieving) begin
        if (recv_current_bit == 0) begin
            recv_current_bit <= 1;
            recv_data_ready <= 0;
        end
        if (recv_current_bit >= 1 && recv_current_bit <= 8) begin
            data_recv[recv_current_bit - 1] <= rx;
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

endtask

endmodule
