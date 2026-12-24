`timescale 1ns / 1ps

module register_file (
    input  wire        clk,
    input  wire        cpu_en,
    input  wire        rf_sel_rs1,
    input  wire        reg_write,
    input  wire [4:0]  rs1,
    input  wire [4:0]  rs2,
    input  wire [4:0]  rd,
    input  wire [31:0] write_data,
    output reg  [31:0] read_data1,
    output wire [31:0] read_data2
);

    reg [31:0] regs [0:31];
    integer i;

    initial begin
        read_data1 = 32'd0;
        for (i = 0; i < 32; i = i + 1)
            regs[i] = 32'd0;
    end

    // Single time-multiplexed read port (16 RAM16SDP4 instead of 32)
    // phase 0: rf_raddr = rs1 -> latched into read_data1
    // phase 1+: rf_raddr = rs2 -> driven live on read_data2
    wire [4:0] rf_raddr = rf_sel_rs1 ? rs1 : rs2;
    assign read_data2 = regs[rf_raddr];

    always @(posedge clk) begin
        if (rf_sel_rs1)
            read_data1 <= read_data2;
        if (cpu_en && reg_write && (rd != 5'd0))
            regs[rd] <= write_data;
    end

endmodule