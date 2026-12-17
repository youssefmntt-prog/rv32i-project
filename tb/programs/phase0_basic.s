# Phase 0 — Hazard-Free Baseline Datapath Smoke Test
addi x1, x0, 15       # x1 = 15
addi x2, x0, 6        # x2 = 6
lui  x3, 0x1          # x3 = 0x00001000 (4096)
nop
nop

add  x4, x1, x2       # x4 = 15 + 6 = 21
nop
nop
nop

sub  x5, x4, x2       # x5 = 21 - 6 = 15
nop
nop
nop

xor  x6, x5, x1       # x6 = 15 ^ 15 = 0
nop
nop
nop

sw   x4, 0(x0)        # mem[0] = 21
nop
nop
nop

lw   x7, 0(x0)        # x7 = 21
nop
nop
nop

add  x8, x7, x3       # x8 = 21 + 4096 = 4117 (tests lw + lui)
nop
nop
nop

ebreak                # Clean simulation halt
