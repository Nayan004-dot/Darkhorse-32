`timescale 1ns / 1ps

module data_memory #(
    parameter MEM_WORDS = 16,
    parameter ADDR_BITS = 4
) (
    input  wire        clk,
    input  wire        cpu_en,
    input  wire        mem_write,
    input  wire        mem_read,
    input  wire [2:0]  funct3,
    input  wire [31:0] addr,
    input  wire [31:0] write_data,
    output wire [31:0] mem_read_data
);

    reg [31:0] mem [0:MEM_WORDS-1];

    wire [ADDR_BITS-1:0] waddr = addr[ADDR_BITS+1:2];

    always @(posedge clk) begin
        if (cpu_en && mem_write)
            mem[waddr] <= write_data;
    end

    // Direct 32-bit word read (wb_sel already gates this on loads)
    assign mem_read_data = mem[waddr];

endmodule