# ECALL traps to handler at 0x4; instructions after it must not retire
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    addi x1, x0, 5
    addi x2, x0, 6
    ecall
    addi x3, x0, 99
    ebreak
