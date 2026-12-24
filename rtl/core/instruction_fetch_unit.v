`timescale 1ns / 1ps

module instruction_fetch_unit (
    input  wire        clk,
    input  wire        cpu_en,
    input  wire        reset,
    input  wire [31:0] imm_addr,
    input  wire [31:0] alu_result,
    input  wire        beq,
    input  wire        bneq,
    input  wire        blt,
    input  wire        bge,
    input  wire        bltu,
    input  wire        bgeu,
    input  wire        jump,
    input  wire        jalr,
    output wire [31:0] pc,
    output wire [31:0] current_pc
);

    wire branch_taken = beq | bneq | blt | bge | bltu | bgeu;

    // 6-bit half-word PC (bits [6:1]) covers 32-word (128-byte) IMEM
    reg  [6:1] pc_reg = 6'd0;
    wire [6:1] pc_half_next = pc_reg + (branch_taken ? imm_addr[6:1] : 6'd2);

    assign pc         = {25'd0, pc_reg, 1'b0};
    assign current_pc = {25'd0, pc_half_next, 1'b0};

    always @(posedge clk) begin
        if (cpu_en) begin
            if (reset)
                pc_reg <= 6'd0;
            else if (jalr || jump)
                pc_reg <= alu_result[6:1];
            else
                pc_reg <= pc_half_next;
        end
    end

endmodule