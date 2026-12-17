    .section .text
    .globl _start
_start:
    li   t0, 0x10000000      # GPU MMIO base
    li   t1, 0
    sw   t1, 0(t0)           # SRC_A
    li   t1, 32
    sw   t1, 4(t0)           # SRC_B
    li   t1, 64
    sw   t1, 8(t0)           # DST
    li   t1, 32
    sw   t1, 12(t0)          # LEN = 32
    lw   t1, 0x34(t0)        # host-selected OP
    sw   t1, 16(t0)          # OP
    li   t1, 1
    sw   t1, 20(t0)          # START
1:  lw   t1, 24(t0)          # STATUS
    andi t1, t1, 2
    beqz t1, 1b
    li   t1, 0x600D
    sw   t1, 32(t0)          # DEBUG = done
    ecall
