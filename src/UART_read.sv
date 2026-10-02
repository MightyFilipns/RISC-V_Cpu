module UART_read(
input wire clock,
input wire rx,
input wire reset,

output reg[7:0] recieve,
output reg recv_data_ready
);

parameter [9:0] CYCLES_PER_BIT = 33; //100_000_000/3_000_000;

reg[7:0] data_recv = 0;
reg[9:0] recv_cntr = 0;
reg recieving = 0;
reg[3:0] recv_current_bit = 0;

(* ASYNC_REG = "true" *)
reg rx1 = 1;
(* ASYNC_REG = "true" *)
reg rx2 = 1;

always_ff @(posedge clock) begin
    if (!reset) begin
        recv_cntr <= 0;
        recieving <= 0;
        recv_data_ready <= 0;
        recv_current_bit <= 0;
    end
    else begin
        rx1 <= rx;
        rx2 <= rx1;
        if (recv_cntr >= CYCLES_PER_BIT - 1'b1) begin
            if (recieving) begin
                if (recv_current_bit == 0) begin
                    recv_current_bit <= 1;
                    recv_data_ready <= 0;
                end else if (recv_current_bit >= 1 && recv_current_bit <= 8) begin
                    data_recv[recv_current_bit - 1] <= rx2;
                    recv_current_bit <= recv_current_bit + 1;
                end else if (recv_current_bit == 9) begin
                    recv_current_bit <= 0;
                    recieving <= 0;
                    recieve <= data_recv;
                    recv_data_ready <= 1;
                end
            end
            recv_cntr <= 0;
        end else begin
            recv_cntr <= recv_cntr + 1;
        end


        if (!rx2 && !recieving) begin
            recieving <= 1;
            recv_cntr <= CYCLES_PER_BIT >> 1;
        end

        if (recv_data_ready) begin
            recv_data_ready <= 0;
        end
    end
end

endmodule
