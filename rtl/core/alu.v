`timescale 1ns / 1ps

module alu (
    input  wire        clk,
    input  wire        sh_load,
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [3:0]  alu_control,
    output reg  [31:0] alu_result,
    output wire        zero
);

    localparam ALU_ADD  = 4'b0000;
    localparam ALU_SUB  = 4'b0001;
    localparam ALU_SLL  = 4'b0010;
    localparam ALU_SRL  = 4'b0011;
    localparam ALU_SRA  = 4'b0100;
    localparam ALU_XOR  = 4'b0101;
    localparam ALU_OR   = 4'b0110;
    localparam ALU_AND  = 4'b0111;
    localparam ALU_SLT  = 4'b1000;
    localparam ALU_SLTU = 4'b1001;

    // 1. Shared 32-bit adder/subtractor for ADD, SUB, SLT, SLTU
    wire        sub_mode = alu_control[3] | alu_control[0];
    wire [31:0] b_eff    = sub_mode ? ~b : b;
    wire [32:0] add_full = {1'b0, a} + {1'b0, b_eff} + {32'd0, sub_mode};
    wire [31:0] sum      = add_full[31:0];
    wire        cout     = add_full[32];

    wire slt_bit = (a[31] != b[31]) ? a[31] : sum[31];
    wire cmp_bit = alu_control[0] ? ~cout : slt_bit;

    // 2. Iterative 1-bit shift register for SLL, SRL, SRA (runs on 27 MHz clk)
    wire is_sll = (alu_control == ALU_SLL);
    wire is_sra = (alu_control == ALU_SRA);

    reg [31:0] sh_reg = 32'd0;
    reg [4:0]  sh_cnt = 5'd0;

    always @(posedge clk) begin
        if (sh_load) begin
            sh_reg <= a;
            sh_cnt <= b[4:0];
        end else if (sh_cnt != 5'd0) begin
            sh_reg <= is_sll ? {sh_reg[30:0], 1'b0}
                             : {(is_sra & sh_reg[31]), sh_reg[31:1]};
            sh_cnt <= sh_cnt - 5'd1;
        end
    end

    // 3. Bitwise logic block (1 LUT4 per bit)
    reg [31:0] logic_out;
    always @(*) begin
        case (alu_control[1:0])
            2'b01:   logic_out = a ^ b;
            2'b10:   logic_out = a | b;
            default: logic_out = a & b; // 2'b11 = ALU_AND
        endcase
    end

    // 4. Final result mux
    always @(*) begin
        case (alu_control)
            ALU_ADD,
            ALU_SUB:  alu_result = sum;
            ALU_SLL,
            ALU_SRL,
            ALU_SRA:  alu_result = sh_reg;
            ALU_XOR,
            ALU_OR,
            ALU_AND:  alu_result = logic_out;
            ALU_SLT,
            ALU_SLTU: alu_result = {31'd0, cmp_bit};
            default:  alu_result = 32'd0;
        endcase
    end

    assign zero = (sum == 32'd0);

endmodule