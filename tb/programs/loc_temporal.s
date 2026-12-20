# loc_temporal.s - Phase 3 locality test: TEMPORAL locality
# Re-read the same 4 words (each in its own cache line) 25 times.
# Expected: 4 cold misses, everything else hits. 1 TLB miss (single page).
    li   x10, 0x400
    li   x15, 25           # iterations
    li   x20, 0
again:
    lw   x5, 0(x10)
    lw   x6, 16(x10)
    lw   x7, 32(x10)
    lw   x8, 48(x10)
    add  x20, x20, x5
    add  x20, x20, x6
    add  x20, x20, x7
    add  x20, x20, x8
    addi x15, x15, -1
    bne  x15, x0, again
    ebreak
