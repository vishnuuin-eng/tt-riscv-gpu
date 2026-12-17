# RISC-V CPU + GPU

One RV32E RISC-V processor plus a 4-lane 16-bit vector GPU compute core,
targeted at Tiny Tapeout IHP (8x2 tiles, 20 MHz).

The CPU runs a small ROM firmware: it launches a GPU kernel over
host-loaded 32-element vectors, polls for completion, and writes 0x600D
to the debug register. GPU operations: ADD, SUB, AND, OR, XOR, SHL1, SHR1
over 16-bit elements, 4 elements per cycle.

## How to test
Connect UART at 115200 8N1 (`ui[0]` RX, `uo[0]` TX) and send:
- `A` + 64 bytes: A[0..31] little-endian 16-bit
- `B` + 64 bytes: B[0..31]
- `O` + 1 byte: op (0=ADD, 1=SUB, 2=AND, 3=OR, 4=XOR, 5=SHL1, 6=SHR1)
- `R`: run
- `S`: status byte (bit2 halted, bit1 fault, bit0 GPU busy)
- `C`: read back C[0..31] as 64 bytes little-endian

A/B buffers are consumed by a run; reload before running again.
`uo[5]` shows halted, `uo[4]` GPU busy, `uio[7:0]` the debug low byte.

## External hardware
A UART host (demo board microcontroller or USB-UART adapter).
