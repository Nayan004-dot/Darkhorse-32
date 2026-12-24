`timescale 1ns / 1ps

module tb_uart_top;
    localparam BAUD_DIV = 4;

    reg  clk         = 1'b0;
    reg  btn_reset_n = 1'b1;
    reg  uart_rx     = 1'b1;
    wire uart_tx, led_r_n, led_g_n, led_b_n;

    always #5 clk = ~clk;

    fpga_top #(.DIV_BIT(5), .BAUD_DIV(BAUD_DIV)) dut (
        .clk         (clk),
        .btn_reset_n (btn_reset_n),
        .uart_rx     (uart_rx),
        .uart_tx     (uart_tx),
        .led_r_n     (led_r_n),
        .led_g_n     (led_g_n),
        .led_b_n     (led_b_n)
    );

    // Capture bytes transmitted by FPGA
    reg [7:0] rx_cap;
    integer   b;
    initial begin
        forever begin
            @(negedge uart_tx);
            repeat (BAUD_DIV + BAUD_DIV/2) @(posedge clk);
            for (b = 0; b < 8; b = b + 1) begin
                rx_cap[b] = uart_tx;
                repeat (BAUD_DIV) @(posedge clk);
            end
            $display("[UART TX] 0x%02x '%s'", rx_cap,
                     (rx_cap >= 8'h20 && rx_cap <= 8'h7e) ? rx_cap : ".");
        end
    end

    task send_byte(input [7:0] val);
        integer k;
        begin
            uart_rx = 1'b0;
            repeat (BAUD_DIV) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                uart_rx = val[k];
                repeat (BAUD_DIV) @(posedge clk);
            end
            uart_rx = 1'b1;
            repeat (BAUD_DIV) @(posedge clk);
        end
    endtask

    task send_word_le(input [31:0] w, inout [7:0] csum);
        begin
            send_byte(w[7:0]);   csum = csum ^ w[7:0];
            send_byte(w[15:8]);  csum = csum ^ w[15:8];
            send_byte(w[23:16]); csum = csum ^ w[23:16];
            send_byte(w[31:24]); csum = csum ^ w[31:24];
        end
    endtask

    reg [7:0] csum;
    initial begin
        // Wait for boot "OK\r\n"
        repeat (1200) @(posedge clk);
        $display("--- Uploading 4-word program to print 'Z' ---");
        send_byte(8'h55);
        send_byte(8'hAA);
        csum = 8'd4;
        send_byte(8'd4);
        send_word_le(32'h10000293, csum); // addi t0, x0, 0x100
        send_word_le(32'h05a00313, csum); // addi t1, x0, 'Z'
        send_word_le(32'h00628023, csum); // sb   t1, 0(t0)
        send_word_le(32'h0000006f, csum); // jal  x0, 0
        send_byte(csum);

        repeat (800) @(posedge clk);
        $finish;
    end
endmodule