# Illegal instruction (all-zero word) traps to handler
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    addi x1, x0, 5
    .word 0x00000000
    addi x3, x0, 99
    ebreak
