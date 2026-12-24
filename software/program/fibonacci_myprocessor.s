# Print Fibonacci sequence: 0 1 1 2 3 5 8
    addi x10, x0, 256   # UART MMIO base address (0x100)
    addi x1,  x0, 0     # a = 0
    addi x2,  x0, 1     # b = 1
    addi x3,  x0, 7     # count = 7 terms
    addi x8,  x0, 32    # ASCII ' ' (space)

fib_loop:
    addi x5, x1, 48     # ASCII digit = a + '0'
    sw   x5, 0(x10)     # send digit
    addi x7, x0, 400    # TX delay
d1: addi x7, x7, -1
    bne  x7, x0, d1

    sw   x8, 0(x10)     # send space
    addi x7, x0, 400    # TX delay
d2: addi x7, x7, -1
    bne  x7, x0, d2

    add  x4, x1, x2     # next = a + b
    add  x1, x2, x0     # a = b
    add  x2, x4, x0     # b = next
    addi x3, x3, -1     # count--
    bne  x3, x0, fib_loop

    # Send '\r' (13) and '\n' (10)
    addi x5, x0, 13
    sw   x5, 0(x10)
    addi x7, x0, 400
d3: addi x7, x7, -1
    bne  x7, x0, d3

    addi x5, x0, 10
    sw   x5, 0(x10)

halt:
    jal  x0, halt
