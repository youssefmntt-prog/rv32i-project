# Phase 3 + Phase 2 interaction: a loop of cache-missing loads (a taken
# branch must wait for each stall), then a misaligned store that must trap.
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    li   x10, 0x400
    li   x11, 4
loop:
    lw   x2, 0(x10)
    addi x10, x10, 16
    addi x11, x11, -1
    bne  x11, x0, loop
    sw   x2, 1(x10)
    addi x6, x0, 99
    ebreak
