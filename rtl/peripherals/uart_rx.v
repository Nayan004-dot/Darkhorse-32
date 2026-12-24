`timescale 1ns / 1ps

module uart_rx #(
    parameter BAUD_DIV = 234
) (
    input  wire       clk,
    input  wire       rx,
    output reg  [7:0] data  = 8'd0,
    output reg        valid = 1'b0
);

    localparam HALF_DIV = BAUD_DIV / 2;

    reg [1:0] sync    = 2'b11;
    reg       busy    = 1'b0;
    reg [7:0] cnt     = 8'd0;
    reg [3:0] bit_idx = 4'd0;
    reg [7:0] shift   = 8'd0;

    always @(posedge clk) begin
        sync  <= {sync[0], rx};
        valid <= 1'b0;

        if (!busy) begin
            if (!sync[1]) begin
                busy    <= 1'b1;
                cnt     <= HALF_DIV - 1;
                bit_idx <= 4'd0;
            end
        end else if (cnt != 8'd0) begin
            cnt <= cnt - 8'd1;
        end else begin
            cnt <= BAUD_DIV - 1;
            if (bit_idx == 4'd0) begin
                // Confirm start bit is still low at center
                if (!sync[1])
                    bit_idx <= 4'd1;
                else
                    busy <= 1'b0;
            end else if (bit_idx <= 4'd8) begin
                shift   <= {sync[1], shift[7:1]};
                bit_idx <= bit_idx + 4'd1;
            end else begin
                // Stop bit center
                busy <= 1'b0;
                if (sync[1]) begin
                    data  <= shift;
                    valid <= 1'b1;
                end
            end
        end
    end

endmodule