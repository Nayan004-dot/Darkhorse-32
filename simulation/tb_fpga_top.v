`timescale 1ns / 1ps

module tb_fpga_top;
    reg  clk = 1'b0;
    reg  btn_reset_n = 1'b1;
    wire led_r_n, led_g_n, led_b_n;

    always #5 clk = ~clk;

    fpga_top #(.DIV_BIT(5)) dut (
        .clk         (clk),
        .btn_reset_n (btn_reset_n),
        .led_r_n     (led_r_n),
        .led_g_n     (led_g_n),
        .led_b_n     (led_b_n)
    );

    integer i;
    initial begin
        for (i = 0; i < 5000; i = i + 1) begin
            @(posedge clk);
            if (led_g_n === 1'b0 || led_r_n === 1'b0) begin
                if (led_g_n === 1'b0 && led_r_n === 1'b1 && led_b_n === 1'b1)
                    $display("FPGA_TOP PASS (G=ON, R=OFF, B=OFF) at clk=%0d", i);
                else
                    $display("FPGA_TOP FAIL (R_n=%b G_n=%b B_n=%b) at clk=%0d",
                             led_r_n, led_g_n, led_b_n, i);
                $finish;
            end
        end
        $display("FPGA_TOP TIMEOUT (R_n=%b G_n=%b B_n=%b)", led_r_n, led_g_n, led_b_n);
        $finish;
    end
endmodule