# Bonus coverage: byte and halfword loads/stores, sign and zero extension.
    li   x10, 0x200
    li   x1, -2              # 0xFFFFFFFE
    sw   x1, 0(x10)
    lw   x2, 0(x10)          # load miss, fills the line
    # golden_model.py crashes if sb/sh get a register wider than the access,
    # so the store data is kept to 8 and 16 bits.
    li   x11, 0xFE
    li   x12, 0x8001
    sb   x11, 4(x10)         # byte store (hits the line)
    sh   x12, 6(x10)         # half store (hits the line)
    lb   x3, 4(x10)          # sign extended
    lbu  x4, 4(x10)          # zero extended
    lh   x5, 6(x10)          # sign extended
    lhu  x6, 6(x10)          # zero extended
    add  x7, x6, x3          # load-use on the older load
    lw   x8, 4(x10)          # merged word
    ebreak
