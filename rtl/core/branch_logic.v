`timescale 1ns / 1ps

module branch_logic (
    input  wire       is_branch,
    input  wire [2:0] funct3,
    input  wire       zero,
    input  wire       alu_result_0,
    output wire       beq,
    output wire       bneq,
    output wire       blt,
    output wire       bge,
    output wire       bltu,
    output wire       bgeu
);

    assign beq  = is_branch && (funct3 == 3'b000) &&  zero;
    assign bneq = is_branch && (funct3 == 3'b001) && ~zero;
    assign blt  = is_branch && (funct3 == 3'b100) &&  alu_result_0;
    assign bge  = is_branch && (funct3 == 3'b101) && ~alu_result_0;
    assign bltu = is_branch && (funct3 == 3'b110) &&  alu_result_0;
    assign bgeu = is_branch && (funct3 == 3'b111) && ~alu_result_0;

endmodule