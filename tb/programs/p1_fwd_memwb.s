addi x1, x0, 12       # x1 = 12
addi x2, x0, 5        # x2 = 5 (independent)
add  x3, x1, x2       # MEM/WB fwd on x1, EX/MEM fwd on x2 -> x3 = 17
addi x4, x0, 3        # x4 = 3 (independent)
sub  x5, x3, x1       # MEM/WB fwd on x3, WB-to-ID bypass on x1 -> x5 = 5
ebreak
