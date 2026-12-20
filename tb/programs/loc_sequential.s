# loc_sequential.s - Phase 3 locality test: SEQUENTIAL access (spatial locality)
# Fill a 64-word (256 B) array, then sum it twice.
# Cache: 16 B lines hold 4 words -> 1 miss + 3 hits per line on pass 1;
# the array fits the 256 B cache, so pass 2 is all hits.
# TLB: the whole array is inside one 256 B page (0x400-0x4FF) -> 1 TLB miss.
    li   x10, 0x400        # base address
    li   x11, 64           # number of words
    li   x12, 0            # i
    mv   x13, x10          # pointer
init:
    sw   x12, 0(x13)       # array[i] = i   (write-through, no-write-allocate)
    addi x13, x13, 4
    addi x12, x12, 1
    bne  x12, x11, init
    li   x15, 2            # passes
    li   x20, 0            # sum
pass:
    mv   x13, x10
    li   x12, 0
sum:
    lw   x14, 0(x13)
    add  x20, x20, x14
    addi x13, x13, 4
    addi x12, x12, 1
    bne  x12, x11, sum
    addi x15, x15, -1
    bne  x15, x0, pass
    ebreak
