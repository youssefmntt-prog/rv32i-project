# tlb_many_pages.s - Phase 3 TLB test: working set EXCEEDS the 4-entry TLB
# 8 pages touched in a cycle, 20 times. With FIFO replacement a cyclic
# pattern over 8 pages in a 4-entry TLB misses every time (thrashing).
# The cache lines are all distinct sets, so the cache itself still hits.
    li   x10, 0x400
    li   x15, 20
    li   x20, 0
loop:
    lw   x5, 0(x10)
    lw   x5, 272(x10)
    lw   x5, 544(x10)
    lw   x5, 816(x10)
    lw   x5, 1088(x10)
    lw   x5, 1360(x10)
    lw   x5, 1632(x10)
    lw   x5, 1904(x10)
    add  x20, x20, x5
    addi x15, x15, -1
    bne  x15, x0, loop
    ebreak
