addi x1, x0, 50       # x1 = 50
sw   x1, 0(x0)        # mem[0] = 50
lw   x2, 0(x0)        # Load x2 = 50
addi x3, x2, 10       # Load-use stall (rs1) -> x3 = 60
lw   x4, 0(x0)        # Load x4 = 50
sub  x5, x3, x4       # Load-use stall (rs2) -> x5 = 10
lw   x6, 0(x0)        # Load x6 = 50
sw   x6, 4(x0)        # Load-use stall + MEM/WB fwd to store_data -> mem[4] = 50
lw   x7, 4(x0)        # Verify mem[4] -> x7 = 50
ebreak
