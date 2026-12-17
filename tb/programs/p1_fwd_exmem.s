addi x1, x0, 4        # x1 = 4
addi x2, x1, 6        # EX/MEM fwd on x1 -> x2 = 10
add  x3, x2, x1       # EX/MEM fwd on x2 -> x3 = 14
sub  x4, x1, x3       # EX/MEM fwd on x3 (rs2) -> x4 = -10
xor  x5, x4, x2       # EX/MEM fwd on x4 (rs1) -> x5 = -10 ^ 10 = -4
ebreak
