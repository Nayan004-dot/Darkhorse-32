`timescale 1ns / 1ps

module fpga_top #(
    parameter DIV_BIT  = 14,  // 27 MHz / 2^15 ~ 824 instr/s (1.21 ms/instr)
    parameter BAUD_DIV = 234  // 27 MHz / 234 ~ 115,385 baud
) (
    input  wire clk,
    input  wire btn_reset_n,
    input  wire uart_rx,
    output wire uart_tx,
    output wire led_r_n,
    output wire led_g_n,
    output wire led_b_n
);

    // 1. Single-clock enable + intra-instruction phase generator
    reg [DIV_BIT:0] div_cnt = {(DIV_BIT+1){1'b0}};
    always @(posedge clk)
        div_cnt <= div_cnt + 1'b1;

    wire cpu_en = &div_cnt;

    reg [1:0] phase = 2'd0;
    always @(posedge clk) begin
        if (cpu_en)
            phase <= 2'd0;
        else if (phase != 2'd2)
            phase <= phase + 2'd1;
    end

    wire rf_sel_rs1 = (phase == 2'd0);
    wire sh_load    = (phase == 2'd1);

    // 2. UART RX & TX
    wire [7:0] rx_data;
    wire       rx_valid;

    uart_rx #(.BAUD_DIV(BAUD_DIV)) u_rx (
        .clk   (clk),
        .rx    (uart_rx),
        .data  (rx_data),
        .valid (rx_valid)
    );

    wire       uart_tx_start;
    wire [7:0] uart_tx_data;

    uart_tx #(.BAUD_DIV(BAUD_DIV)) u_tx (
        .clk   (clk),
        .start (uart_tx_start),
        .data  (uart_tx_data),
        .tx    (uart_tx),
        .busy  ()
    );

    // 3. Hardware Upload FSM: 0x55, 0xAA, LEN, (LEN*4 LE bytes), XOR_CSUM
    localparam [2:0]
        S_IDLE = 3'd0,
        S_SYNC = 3'd1,
        S_LEN  = 3'd2,
        S_DATA = 3'd3,
        S_CSUM = 3'd4;

    reg [2:0] state     = S_IDLE;
    reg [4:0] rem_words = 5'd0;
    reg [4:0] word_idx  = 5'd0;
    reg [1:0] byte_idx  = 2'd0;
    reg [7:0] csum      = 8'd0;
    reg       cpu_hold  = 1'b0;
    reg       rx_err    = 1'b0;

    wire       imem_we    = (state == S_DATA) && rx_valid;
    wire [3:0] imem_be    = 4'b0001 << byte_idx;
    wire [4:0] imem_waddr = word_idx;
    wire [7:0] imem_wdata = rx_data;

    wire upload_ok = (state == S_CSUM) && rx_valid && (rx_data == csum);

    always @(posedge clk) begin
        if (rx_valid) begin
            case (state)
                S_IDLE: begin
                    if (rx_data == 8'h55)
                        state <= S_SYNC;
                end

                S_SYNC: begin
                    if (rx_data == 8'hAA) begin
                        cpu_hold <= 1'b1;
                        rx_err   <= 1'b0;
                        state    <= S_LEN;
                    end else if (rx_data != 8'h55) begin
                        state <= S_IDLE;
                    end
                end

                S_LEN: begin
                    word_idx <= 5'd0;
                    byte_idx <= 2'd0;
                    csum     <= rx_data;
                    if (rx_data == 8'd0) begin
                        state <= S_IDLE; // Hold CPU in reset without overwriting IMEM
                    end else if (rx_data > 8'd32) begin
                        rx_err <= 1'b1;
                        state  <= S_IDLE;
                    end else begin
                        rem_words <= rx_data[4:0] - 5'd1; // 32 wraps cleanly to 5'd31 (counts 31..0)
                        state     <= S_DATA;
                    end
                end

                S_DATA: begin
                    csum <= csum ^ rx_data;
                    if (byte_idx == 2'd3) begin
                        byte_idx <= 2'd0;
                        if (rem_words == 5'd0) begin
                            state <= S_CSUM;
                        end else begin
                            rem_words <= rem_words - 5'd1;
                            word_idx  <= word_idx + 5'd1;
                        end
                    end else begin
                        byte_idx <= byte_idx + 2'd1;
                    end
                end

                S_CSUM: begin
                    if (rx_data == csum) begin
                        cpu_hold <= 1'b0;
                        rx_err   <= 1'b0;
                    end else begin
                        rx_err <= 1'b1; // Keep cpu_hold=1 on checksum error
                    end
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    // 4. Reset controller (power-on, button A, and post-upload PC=0 restart)
    reg [1:0] btn_sync = 2'b11;
    reg [1:0] por_cnt  = 2'd0;

    always @(posedge clk) begin
        if (upload_ok) begin
            por_cnt <= 2'd0;
        end else if (cpu_en) begin
            btn_sync <= {btn_sync[0], btn_reset_n};
            if (por_cnt != 2'd3)
                por_cnt <= por_cnt + 2'd1;
        end
    end

    wire cpu_reset = cpu_hold || (por_cnt != 2'd3) || (~btn_sync[1]);

    // 5. RV32I Core
    top u_core (
        .clk           (clk),
        .cpu_en        (cpu_en),
        .rf_sel_rs1    (rf_sel_rs1),
        .sh_load       (sh_load),
        .reset         (cpu_reset),
        .imem_we       (imem_we),
        .imem_be       (imem_be),
        .imem_waddr    (imem_waddr),
        .imem_wdata    (imem_wdata),
        .uart_tx_start (uart_tx_start),
        .uart_tx_data  (uart_tx_data)
    );

    // 6. Active-low RGB status LEDs
    assign led_r_n = ~rx_err;                  // Red   = upload length/checksum error
    assign led_b_n = ~(cpu_hold && !rx_err);   // Blue  = held / uploading
    assign led_g_n = ~(!cpu_hold && !rx_err);  // Green = running

endmodule