# Phase 3 + Phase 2 interaction: a misaligned load right after
# cache misses and TLB misses (two different pages).
# The trap must fire, x4 must stay unwritten, and the cache must not see the access.
    j    main
handler:
    addi x31, x0, 77
    ebreak
main:
    li   x10, 0x400
    li   x1, 11
    sw   x1, 0(x10)
    sw   x1, 256(x10)
    lw   x2, 0(x10)
    lw   x3, 256(x10)
    lw   x4, 2(x10)
    addi x5, x0, 99
    ebreak
