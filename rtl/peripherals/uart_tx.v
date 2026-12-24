`timescale 1ns / 1ps

module uart_tx #(
    parameter BAUD_DIV = 234 // 27,000,000 / 234 = 115,385 baud (+0.16% error)
) (
    input  wire       clk,
    input  wire       start,
    input  wire [7:0] data,
    output wire       tx,
    output wire       busy
);

    reg [9:0] shift   = 10'h3ff; // idle high
    reg [3:0] bit_cnt = 4'd0;
    reg [7:0] cnt     = 8'd0;

    assign tx   = shift[0];
    assign busy = (bit_cnt != 4'd0);

    always @(posedge clk) begin
        if (start && !busy) begin
            shift   <= {1'b1, data, 1'b0}; // {stop, data[7:0], start}
            bit_cnt <= 4'd10;
            cnt     <= BAUD_DIV - 1;
        end else if (busy) begin
            if (cnt != 8'd0) begin
                cnt <= cnt - 8'd1;
            end else begin
                shift   <= {1'b1, shift[9:1]};
                bit_cnt <= bit_cnt - 4'd1;
                cnt     <= BAUD_DIV - 1;
            end
        end
    end

endmodule