# Misaligned LW (addr 65) traps; x4 must stay unwritten
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    addi x10, x0, 64
    addi x1, x0, 5
    lw   x4, 1(x10)
    addi x3, x0, 99
    ebreak
