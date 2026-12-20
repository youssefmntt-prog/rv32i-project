# Older instr before ECALL must retire; younger must not
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    addi x1, x0, 5
    addi x5, x0, 7
    ecall
    addi x3, x0, 99
    ebreak
