    addi x1, x0, 5
    addi x2, x0, 10
    lui  x7, 0x12345000
    nop
    nop
    nop
    add  x3, x1, x2
    sub  x4, x2, x1
    xor  x5, x1, x2
    nop
    nop
    nop
    sw   x3, 0(x0)
    nop
    nop
    nop
    lw   x6, 0(x0)
    nop
    nop
    nop
    ebreak
