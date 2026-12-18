# tlb_few_pages.s - Phase 3 TLB test: working set FITS the 4-entry TLB
# 3 pages (0x400, 0x500, 0x600 + different offsets so cache sets differ),
# touched 30 times. Expected: 3 TLB misses (cold), all other accesses hit.
    li   x10, 0x400
    li   x15, 30
    li   x20, 0
loop:
    lw   x5, 0(x10)        # page 0x4xx
    lw   x6, 272(x10)      # 0x510 page 0x5xx
    lw   x7, 544(x10)      # 0x620 page 0x6xx
    add  x20, x20, x5
    add  x20, x20, x6
    add  x20, x20, x7
    addi x15, x15, -1
    bne  x15, x0, loop
    ebreak
