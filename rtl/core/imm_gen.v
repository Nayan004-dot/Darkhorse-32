`timescale 1ns / 1ps

module imm_gen (
    input  wire [31:0] instr,
    output reg  [31:0] imm_out,   // I, S, U, J types -> ALU Src B mux
    output wire [31:0] imm_addr   // B-type byte offset -> IFU
);

    // Always-decoded B-type offset (LSB forced to 0)
    assign imm_addr = {
        {19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0
    };

    always @(*) begin
        case (instr[6:0])
            // I-type: ALU-imm, Loads, JALR
            7'b0010011,
            7'b0000011,
            7'b1100111: imm_out = {{20{instr[31]}}, instr[31:20]};

            // S-type: Stores
            7'b0100011: imm_out = {{20{instr[31]}}, instr[31:25], instr[11:7]};

            // U-type: LUI, AUIPC
            7'b0110111,
            7'b0010111: imm_out = {instr[31:12], 12'b0};

            // J-type: JAL
            7'b1101111: imm_out = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

            default:    imm_out = 32'd0;
        endcase
    end

endmodule