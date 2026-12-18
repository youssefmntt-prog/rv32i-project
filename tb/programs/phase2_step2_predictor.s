# Step 2 verification: 8-iteration loop (hazard-free spacing)
# Tests cold start (mispredict), 6 steady-state taken hits, and loop exit.
    addi x1, x0, 0           # i = 0
    addi x2, x0, 8           # limit = 8
    addi x3, x0, 0           # sum = 0
    nop

loop:
    add  x3, x3, x1          # sum += i
    addi x1, x1, 1           # i++
    nop
    nop
    nop
    bne  x1, x2, loop        # taken 7 times, not taken on 8th

    sw   x3, 0(x0)           # mem[0] = 28 (0x1c)
    ebreak
