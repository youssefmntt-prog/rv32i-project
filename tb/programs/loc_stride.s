# loc_stride.s - Phase 3 locality test: CONFLICT misses (bad locality)
# 0x400 and 0x500 are 256 B apart = the cache size, so they map to the same
# set of the direct-mapped cache and evict each other on every access.
# Expected: every load misses; only 2 TLB misses (2 pages, both fit the TLB).
    li   x10, 0x400
    li   x11, 0x500
    li   x15, 20
    li   x20, 0
ping:
    lw   x5, 0(x10)
    lw   x6, 0(x11)
    add  x20, x20, x5
    add  x20, x20, x6
    addi x15, x15, -1
    bne  x15, x0, ping
    ebreak
