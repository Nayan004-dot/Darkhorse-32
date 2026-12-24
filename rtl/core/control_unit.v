`timescale 1ns / 1ps

module control_unit (
    input  wire [6:0] opcode,       // instr[6:0]
    input  wire [2:0] funct3,       // instr[14:12]
    input  wire       funct7_5,     // instr[30]
    output reg        reg_write,
    output reg  [1:0] alu_src_a,    // 00: rs1, 01: pc, 10: 32'd0
    output reg        alu_src_b,    // 0: rs2, 1: imm_out
    output reg  [3:0] alu_control,
    output reg        mem_read,
    output reg        mem_write,
    output reg  [1:0] wb_sel,       // 00: current_pc (pc+4), 01: alu_result, 10: mem_read_data
    output reg        is_branch,
    output reg        jump,
    output reg        jalr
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

    always @(*) begin
        reg_write   = 1'b0;
        alu_src_a   = 2'b00;
        alu_src_b   = 1'b0;
        alu_control = ALU_ADD;
        mem_read    = 1'b0;
        mem_write   = 1'b0;
        wb_sel      = 2'b01;
        is_branch   = 1'b0;
        jump        = 1'b0;
        jalr        = 1'b0;

        case (opcode)
            // R-type: add, sub, sll, slt, sltu, xor, srl, sra, or, and
            7'b0110011: begin
                reg_write = 1'b1;
                alu_src_a = 2'b00;
                alu_src_b = 1'b0;
                wb_sel    = 2'b01;
                case (funct3)
                    3'b000:  alu_control = funct7_5 ? ALU_SUB : ALU_ADD;
                    3'b001:  alu_control = ALU_SLL;
                    3'b010:  alu_control = ALU_SLT;
                    3'b011:  alu_control = ALU_SLTU;
                    3'b100:  alu_control = ALU_XOR;
                    3'b101:  alu_control = funct7_5 ? ALU_SRA : ALU_SRL;
                    3'b110:  alu_control = ALU_OR;
                    3'b111:  alu_control = ALU_AND;
                    default: alu_control = ALU_ADD;
                endcase
            end

            // I-type ALU: addi, slti, sltiu, xori, ori, andi, slli, srli, srai
            7'b0010011: begin
                reg_write = 1'b1;
                alu_src_a = 2'b00;
                alu_src_b = 1'b1;
                wb_sel    = 2'b01;
                case (funct3)
                    3'b000:  alu_control = ALU_ADD; // Never check funct7_5 here
                    3'b001:  alu_control = ALU_SLL;
                    3'b010:  alu_control = ALU_SLT;
                    3'b011:  alu_control = ALU_SLTU;
                    3'b100:  alu_control = ALU_XOR;
                    3'b101:  alu_control = funct7_5 ? ALU_SRA : ALU_SRL;
                    3'b110:  alu_control = ALU_OR;
                    3'b111:  alu_control = ALU_AND;
                    default: alu_control = ALU_ADD;
                endcase
            end

            // Loads: lb, lh, lw, lbu, lhu
            7'b0000011: begin
                reg_write   = 1'b1;
                alu_src_a   = 2'b00;
                alu_src_b   = 1'b1;
                alu_control = ALU_ADD;
                mem_read    = 1'b1;
                wb_sel      = 2'b10;
            end

            // Stores: sb, sh, sw
            7'b0100011: begin
                alu_src_a   = 2'b00;
                alu_src_b   = 1'b1;
                alu_control = ALU_ADD;
                mem_write   = 1'b1;
            end

            // Branches: beq, bne, blt, bge, bltu, bgeu
            7'b1100011: begin
                alu_src_a = 2'b00;
                alu_src_b = 1'b0;
                is_branch = 1'b1;
                case (funct3)
                    3'b000, 3'b001: alu_control = ALU_SUB;
                    3'b100, 3'b101: alu_control = ALU_SLT;
                    3'b110, 3'b111: alu_control = ALU_SLTU;
                    default:        alu_control = ALU_SUB;
                endcase
            end

            // JAL
           // JAL: rd = pc + 4; pc = pc + J-type imm (via ALU)
          7'b1101111: begin
              reg_write   = 1'b1;
              alu_src_a   = 2'b01;
              alu_src_b   = 1'b1;
              alu_control = ALU_ADD;
              wb_sel      = 2'b00;
              jump        = 1'b1;
          end

            // JALR
            7'b1100111: begin
                reg_write   = 1'b1;
                alu_src_a   = 2'b00;
                alu_src_b   = 1'b1;
                alu_control = ALU_ADD;
                wb_sel      = 2'b00;
                jalr        = 1'b1;
            end

            // LUI: rd = 0 + (imm << 12)
            7'b0110111: begin
                reg_write   = 1'b1;
                alu_src_a   = 2'b10;
                alu_src_b   = 1'b1;
                alu_control = ALU_ADD;
                wb_sel      = 2'b01;
            end

            // AUIPC: rd = pc + (imm << 12)
            7'b0010111: begin
                reg_write   = 1'b1;
                alu_src_a   = 2'b01;
                alu_src_b   = 1'b1;
                alu_control = ALU_ADD;
                wb_sel      = 2'b01;
            end

            default: ;
        endcase
    end

endmodule