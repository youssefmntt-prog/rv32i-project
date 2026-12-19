# Misaligned SW (addr 66) traps; memory must NOT be written.
# Handler reads back both words to prove it.
    j    main
handler:
    lw   x20, 0(x10)
    lw   x21, 4(x10)
    ebreak
main:
    addi x10, x0, 64
    addi x1, x0, 5
    addi x2, x0, 9
    nop
    nop
    nop
    sw   x1, 0(x10)
    sw   x2, 2(x10)
    addi x3, x0, 99
    ebreak
