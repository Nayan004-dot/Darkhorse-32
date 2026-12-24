`timescale 1ns / 1ps

module tb_top;

    localparam [31:0] HALT_INSTR = 32'h0000006f; // jal x0, 0
    localparam [31:0] HALT_PC    = 32'h000000f8;
    localparam        MAX_CYCLES = 200;

    reg         clk;
    reg         reset;
    wire [31:0] dbg_pc;
    wire [31:0] dbg_instr;
    wire [31:0] dbg_alu_result;
    wire [31:0] dbg_wb_data;

    integer cycles;
    integer errors;

    top dut (
        .clk            (clk),
        .reset          (reset),
        .dbg_pc         (dbg_pc),
        .dbg_instr      (dbg_instr),
        .dbg_alu_result (dbg_alu_result),
        .dbg_wb_data    (dbg_wb_data)
    );

    // 100 MHz simulation clock (10 ns period)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    task check_reg;
        input [4:0]   idx;
        input [31:0]  expected;
        input [127:0] name;
        begin
            if (dut.u_regfile.regs[idx] !== expected) begin
                $display("FAIL [%0s] x%0d: got 0x%08h, expected 0x%08h",
                         name, idx, dut.u_regfile.regs[idx], expected);
                errors = errors + 1;
            end else begin
                $display("PASS [%0s] x%0d = 0x%08h", name, idx, expected);
            end
        end
    endtask

    task check_mem;
        input [7:0]   word_idx;
        input [31:0]  expected;
        input [127:0] name;
        reg   [31:0]  actual;
        begin
            actual = {dut.u_dmem.mem3[word_idx],
                      dut.u_dmem.mem2[word_idx],
                      dut.u_dmem.mem1[word_idx],
                      dut.u_dmem.mem0[word_idx]};
            if (actual !== expected) begin
                $display("FAIL [%0s] DMEM[%0d] (0x%02h): got 0x%08h, expected 0x%08h",
                         name, word_idx, {word_idx, 2'b00}, actual, expected);
                errors = errors + 1;
            end else begin
                $display("PASS [%0s] DMEM[%0d] (0x%02h) = 0x%08h",
                         name, word_idx, {word_idx, 2'b00}, expected);
            end
        end
    endtask

    initial begin
        $dumpfile("rv32i_single_cycle.vcd");
        $dumpvars(0, tb_top);

        errors = 0;
        cycles = 0;
        reset  = 1'b1;

        // Hold synchronous reset across 2 rising edges, release cleanly on negedge
        repeat (2) @(negedge clk);
        reset = 1'b0;
        #1; // let reset release and combinational fetch/decode settle

        $display("CYC | PC       | INSTR    | ALU      | WB       | RW MR MW | FLOW");
        $display("----+----------+----------+----------+----------+----------+-----");

        // Run until halt instruction or watchdog timeout
        while (dbg_instr !== HALT_INSTR && cycles < MAX_CYCLES) begin
            $display("%3d | %08h | %08h | %08h | %08h |  %b  %b  %b | %s",
                     cycles,
                     dbg_pc,
                     dbg_instr,
                     dbg_alu_result,
                     dbg_wb_data,
                     dut.u_cu.reg_write,
                     dut.u_cu.mem_read,
                     dut.u_cu.mem_write,
                     dut.u_ifu.jalr         ? "JALR" :
                     dut.u_ifu.jump         ? "JUMP" :
                     dut.u_ifu.branch_taken ? "BR  " : "NEXT");
            @(posedge clk);
            #1; // allow non-blocking updates and next combinational fetch to settle
            cycles = cycles + 1;
        end

        $display("----+----------+----------+----------+----------+----------+-----");

        if (dbg_instr !== HALT_INSTR) begin
            $display("FAIL [WATCHDOG] timed out after %0d cycles at PC=0x%08h (INSTR=0x%08h)",
                     cycles, dbg_pc, dbg_instr);
            $finish;
        end else begin
            $display("HALT reached in %0d cycles at PC=0x%08h", cycles, dbg_pc);
        end

        if (dbg_pc !== HALT_PC) begin
            $display("FAIL [HALT_PC] got 0x%08h, expected 0x%08h", dbg_pc, HALT_PC);
            errors = errors + 1;
        end else begin
            $display("PASS [HALT_PC] PC = 0x%08h", HALT_PC);
        end

        // x0 protection + I-type ALU
        check_reg(5'd0,  32'h00000000, "x0 hardwired");
        check_reg(5'd1,  32'h00000005, "addi +5");
        check_reg(5'd2,  32'hfffffffd, "addi -3");
        check_reg(5'd3,  32'h00000001, "slti");
        check_reg(5'd4,  32'h00000000, "sltiu");
        check_reg(5'd5,  32'h0000000a, "xori");
        check_reg(5'd6,  32'h0000000d, "ori");
        check_reg(5'd7,  32'h00000001, "andi");
        check_reg(5'd8,  32'h00000014, "slli");
        check_reg(5'd9,  32'h7ffffffe, "srli");
        check_reg(5'd10, 32'hfffffffe, "srai");

        // R-type ALU
        check_reg(5'd11, 32'h00000002, "add");
        check_reg(5'd12, 32'h00000008, "sub");
        check_reg(5'd13, 32'h00000014, "sll");
        check_reg(5'd14, 32'h00000001, "slt");
        check_reg(5'd15, 32'h00000000, "sltu");
        check_reg(5'd16, 32'hfffffff8, "xor");
        check_reg(5'd17, 32'h3fffffff, "srl");
        check_reg(5'd18, 32'hffffffff, "sra");
        check_reg(5'd19, 32'hfffffffd, "or");
        check_reg(5'd20, 32'h00000005, "and");

        // U-type
        check_reg(5'd21, 32'h12345000, "lui");
        check_reg(5'd22, 32'h00001064, "auipc");

        // Loads
        check_reg(5'd23, 32'hfffffffd, "lw");
        check_reg(5'd24, 32'h000000fd, "lbu");
        check_reg(5'd25, 32'hfffffffd, "lb");
        check_reg(5'd26, 32'hffffffff, "lh off+2");
        check_reg(5'd27, 32'h0000fffd, "lhu off+6");

        // Backward branch loop, poison bitmask, and final jalr link
        check_reg(5'd28, 32'h00000000, "loop cnt==0");
        check_reg(5'd29, 32'h00000006, "loop sum==6");
        check_reg(5'd30, 32'h00000000, "poison==0");
        check_reg(5'd31, 32'h000000f0, "jalr link");

        // Data memory checks (byte lanes, jump links, branch fall-throughs, x0 store)
        check_mem(8'd0,  32'hfffffffd, "sw x2");
        check_mem(8'd1,  32'hfffd0500, "sb+sh");
        check_mem(8'd2,  32'h000000e0, "jal link");
        check_mem(8'd3,  32'h000000f0, "jalr link");
        check_mem(8'd4,  32'h00000005, "bltu fall");
        check_mem(8'd5,  32'h00000005, "beq fall");
        check_mem(8'd6,  32'h00000000, "sw x0==0");

        if (errors == 0)
            $display("==== ALL RV32I TESTS PASSED (%0d cycles) ====", cycles);
        else
            $display("==== %0d TEST(S) FAILED ====", errors);

        $finish;
    end

endmodule