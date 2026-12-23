# Bonus coverage: the NOT-taken side of BEQ/BLT/BGE/BLTU/BGEU, plus JALR.
# x31 counts the fall-throughs; it must end at 5.
    addi x1, x0, 10
    addi x2, x0, -5          # large unsigned value
    addi x31, x0, 0

    beq  x1, x2, fail        # 10 == -5        no
    addi x31, x31, 1
    blt  x1, x2, fail        # 10 <  -5 signed no
    addi x31, x31, 1
    bge  x2, x1, fail        # -5 >= 10 signed no
    addi x31, x31, 1
    bltu x2, x1, fail        # huge <  10      no
    addi x31, x31, 1
    bgeu x1, x2, fail        # 10 >= huge      no
    addi x31, x31, 1

    jal  x5, func            # call
    addi x6, x0, 6           # runs after the return
    ebreak

func:
    addi x7, x0, 7
    jalr x0, 0(x5)           # return (JALR)

fail:
    addi x20, x0, 999
    ebreak
