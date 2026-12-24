`timescale 1ns / 1ps

module instruction_memory #(
    parameter MEM_WORDS = 32,
    parameter ADDR_BITS = 5
) (
    input  wire                 clk,
    input  wire                 we,
    input  wire [3:0]           be,
    input  wire [ADDR_BITS-1:0] waddr,
    input  wire [7:0]           wdata,
    input  wire [31:0]          pc,
    output wire [31:0]          instr
);

    reg [7:0] mem0 [0:MEM_WORDS-1];
    reg [7:0] mem1 [0:MEM_WORDS-1];
    reg [7:0] mem2 [0:MEM_WORDS-1];
    reg [7:0] mem3 [0:MEM_WORDS-1];

    integer i;
    initial begin
        for (i = 0; i < MEM_WORDS; i = i + 1) begin
            mem0[i] = 8'h6f; // jal x0, 0 (halt)
            mem1[i] = 8'h00;
            mem2[i] = 8'h00;
            mem3[i] = 8'h00;
        end
        // Default power-up boot program: print "OK\r\n" to 0x100, then halt
        // 0: addi t0, x0, 0x100  (0x10000293)
        mem0[0] = 8'h93; mem1[0] = 8'h02; mem2[0] = 8'h00; mem3[0] = 8'h10;
        // 1: addi t1, x0, 'O'    (0x04f00313)
        mem0[1] = 8'h13; mem1[1] = 8'h03; mem2[1] = 8'hf0; mem3[1] = 8'h04;
        // 2: sb   t1, 0(t0)      (0x00628023)
        mem0[2] = 8'h23; mem1[2] = 8'h80; mem2[2] = 8'h62; mem3[2] = 8'h00;
        // 3: addi t1, x0, 'K'    (0x04b00313)
        mem0[3] = 8'h13; mem1[3] = 8'h03; mem2[3] = 8'hb0; mem3[3] = 8'h04;
        // 4: sb   t1, 0(t0)
        mem0[4] = 8'h23; mem1[4] = 8'h80; mem2[4] = 8'h62; mem3[4] = 8'h00;
        // 5: addi t1, x0, '\r'   (0x00d00313)
        mem0[5] = 8'h13; mem1[5] = 8'h03; mem2[5] = 8'hd0; mem3[5] = 8'h00;
        // 6: sb   t1, 0(t0)
        mem0[6] = 8'h23; mem1[6] = 8'h80; mem2[6] = 8'h62; mem3[6] = 8'h00;
        // 7: addi t1, x0, '\n'   (0x00a00313)
        mem0[7] = 8'h13; mem1[7] = 8'h03; mem2[7] = 8'ha0; mem3[7] = 8'h00;
        // 8: sb   t1, 0(t0)
        mem0[8] = 8'h23; mem1[8] = 8'h80; mem2[8] = 8'h62; mem3[8] = 8'h00;
        // 9: jal  x0, 0          (0x0000006f) -- already filled above
    end

    always @(posedge clk) begin
        if (we) begin
            if (be[0]) mem0[waddr] <= wdata;
            if (be[1]) mem1[waddr] <= wdata;
            if (be[2]) mem2[waddr] <= wdata;
            if (be[3]) mem3[waddr] <= wdata;
        end
    end

    wire [ADDR_BITS-1:0] raddr = pc[ADDR_BITS+1:2];
    assign instr = {mem3[raddr], mem2[raddr], mem1[raddr], mem0[raddr]};

endmodule