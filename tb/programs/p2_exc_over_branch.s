# ECALL (older) and a taken BEQ (younger) in flight together:
# the exception must win, the branch redirect must be ignored
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    addi x1, x0, 1
    ecall
    beq  x1, x1, target
    addi x3, x0, 99
target:
    addi x4, x0, 44
    ebreak
