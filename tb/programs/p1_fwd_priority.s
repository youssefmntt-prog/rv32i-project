addi x1, x0, 10       # Old value of x1 = 10 (will be in MEM/WB)
addi x1, x0, 25       # Newer value of x1 = 25 (will be in EX/MEM)
add  x2, x1, x1       # Must pick 25 (EX/MEM), NOT 10 -> x2 = 50
addi x1, x0, 7        # Update x1 = 7
nop                   # x1 moves to MEM/WB
add  x3, x1, x2       # MEM/WB fwd on x1 (7), EX/MEM on x2 (50) -> x3 = 57
ebreak
