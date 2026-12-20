    addi x1, x0, 10          # x1 = 10
    addi x2, x0, 10          # x2 = 10
    addi x3, x0, -5          # x3 = -5 (0xfffffffb as unsigned)
    nop

    beq  x1, x2, L_beq_ok    # taken (10 == 10)
    addi x10, x0, 99         # wrong path: must be flushed
L_beq_ok:
    addi x10, x0, 1

    bne  x1, x2, L_fail      # not taken (10 != 10 is false)
    addi x11, x0, 2

    blt  x3, x1, L_blt_ok    # taken (-5 < 10 signed)
    addi x12, x0, 99         # wrong path: must be flushed
L_blt_ok:
    addi x12, x0, 3

    bge  x1, x3, L_bge_ok    # taken (10 >= -5 signed)
    addi x13, x0, 99         # wrong path: must be flushed
L_bge_ok:
    addi x13, x0, 4

    bltu x1, x3, L_bltu_ok   # taken (10 < 0xfffffffb unsigned)
    addi x14, x0, 99         # wrong path: must be flushed
L_bltu_ok:
    addi x14, x0, 5

    bgeu x3, x1, L_bgeu_ok   # taken (0xfffffffb >= 10 unsigned)
    addi x15, x0, 99         # wrong path: must be flushed
L_bgeu_ok:
    addi x15, x0, 6
    ebreak

L_fail:
    addi x20, x0, 999
    ebreak
