# ECALL on the wrong path of a taken branch must NOT trap
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    addi x1, x0, 1
    beq  x1, x1, target
    ecall
    addi x3, x0, 99
target:
    addi x4, x0, 44
    ebreak
