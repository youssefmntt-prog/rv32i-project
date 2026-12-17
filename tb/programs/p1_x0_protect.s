addi x0, x0, 99       # Attempt write 99 to x0
add  x1, x0, x0       # Must read 0, NOT 99 -> x1 = 0
addi x2, x0, 42       # x2 = 42
sw   x2, 0(x0)        # mem[0] = 42
lw   x0, 0(x0)        # Load into x0 (must NOT stall or forward 42)
add  x3, x0, x2       # Must read x0 = 0 -> x3 = 42
ebreak
