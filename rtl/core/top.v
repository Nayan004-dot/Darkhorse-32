`timescale 1ns / 1ps

module top (
    input  wire        clk,
    input  wire        cpu_en,
    input  wire        rf_sel_rs1,
    input  wire        sh_load,
    input  wire        reset,
    // Instruction memory upload port
    input  wire        imem_we,
    input  wire [3:0]  imem_be,
    input  wire [4:0]  imem_waddr,
    input  wire [7:0]  imem_wdata,
    // Memory-mapped UART TX (write to addr[8] == 1, e.g., 0x100)
    output wire        uart_tx_start,
    output wire [7:0]  uart_tx_data
);

    wire [31:0] pc, current_pc, instr;
    wire [31:0] imm_addr, imm_out;
    wire [31:0] read_data1, read_data2;
    reg  [31:0] alu_in_a;
    wire [31:0] alu_in_b, alu_result;
    wire [31:0] mem_read_data;
    reg  [31:0] write_data;

    wire        reg_write, alu_src_b, mem_read, mem_write, is_branch, jump, jalr;
    wire [1:0]  alu_src_a, wb_sel;
    wire [3:0]  alu_control;
    wire        zero;
    wire        beq, bneq, blt, bge, bltu, bgeu;

    wire is_mmio         = alu_result[8];
    wire dmem_we         = mem_write && !is_mmio && !reset;
    assign uart_tx_start = cpu_en && !reset && mem_write && is_mmio;
    assign uart_tx_data  = read_data2[7:0];

    instruction_fetch_unit u_ifu (
        .clk        (clk),
        .cpu_en     (cpu_en),
        .reset      (reset),
        .imm_addr   (imm_addr),
        .alu_result (alu_result),
        .beq        (beq),
        .bneq       (bneq),
        .blt        (blt),
        .bge        (bge),
        .bltu       (bltu),
        .bgeu       (bgeu),
        .jump       (jump),
        .jalr       (jalr),
        .pc         (pc),
        .current_pc (current_pc)
    );

    instruction_memory #(
        .MEM_WORDS (32),
        .ADDR_BITS (5)
    ) u_imem (
        .clk   (clk),
        .we    (imem_we),
        .be    (imem_be),
        .waddr (imem_waddr),
        .wdata (imem_wdata),
        .pc    (pc),
        .instr (instr)
    );

    control_unit u_cu (
        .opcode      (instr[6:0]),
        .funct3      (instr[14:12]),
        .funct7_5    (instr[30]),
        .reg_write   (reg_write),
        .alu_src_a   (alu_src_a),
        .alu_src_b   (alu_src_b),
        .alu_control (alu_control),
        .mem_read    (mem_read),
        .mem_write   (mem_write),
        .wb_sel      (wb_sel),
        .is_branch   (is_branch),
        .jump        (jump),
        .jalr        (jalr)
    );

    branch_logic u_branch_logic (
        .is_branch    (is_branch),
        .funct3       (instr[14:12]),
        .zero         (zero),
        .alu_result_0 (alu_result[0]),
        .beq          (beq),
        .bneq         (bneq),
        .blt          (blt),
        .bge          (bge),
        .bltu         (bltu),
        .bgeu         (bgeu)
    );

    register_file u_regfile (
        .clk        (clk),
        .cpu_en     (cpu_en && !reset),
        .rf_sel_rs1 (rf_sel_rs1),
        .reg_write  (reg_write),
        .rs1        (instr[19:15]),
        .rs2        (instr[24:20]),
        .rd         (instr[11:7]),
        .write_data (write_data),
        .read_data1 (read_data1),
        .read_data2 (read_data2)
    );

    imm_gen u_imm_gen (
        .instr    (instr),
        .imm_out  (imm_out),
        .imm_addr (imm_addr)
    );

    always @(*) begin
        case (alu_src_a)
            2'b00:   alu_in_a = read_data1;
            2'b01:   alu_in_a = pc;
            2'b10:   alu_in_a = 32'd0;
            default: alu_in_a = read_data1;
        endcase
    end

    assign alu_in_b = alu_src_b ? imm_out : read_data2;

    alu u_alu (
        .clk         (clk),
        .sh_load     (sh_load),
        .a           (alu_in_a),
        .b           (alu_in_b),
        .alu_control (alu_control),
        .alu_result  (alu_result),
        .zero        (zero)
    );

    data_memory #(
        .MEM_WORDS (16),
        .ADDR_BITS (4)
    ) u_dmem (
        .clk           (clk),
        .cpu_en        (cpu_en),
        .mem_write     (dmem_we),
        .mem_read      (mem_read),
        .funct3        (instr[14:12]),
        .addr          (alu_result),
        .write_data    (read_data2),
        .mem_read_data (mem_read_data)
    );

    always @(*) begin
        case (wb_sel)
            2'b00:   write_data = current_pc;
            2'b01:   write_data = alu_result;
            2'b10:   write_data = mem_read_data;
            default: write_data = alu_result;
        endcase
    end

endmodule