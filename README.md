# RISC-V CPU + GPU — Tiny Tapeout IHP

One RV32E RISC-V processor plus a 4-lane 16-bit vector GPU compute core,
targeted at Tiny Tapeout IHP shuttle TTIHP27a (ihp-sg13cmos5l PDK),
8x2 tiles, 20 MHz.

## Architecture

- **CPU** (`src/cpu_rv32e_small.v`): custom multicycle RV32E core,
  16 registers, iterative 1-bit-per-cycle shifts instead of a barrel
  shifter. Supports LUI/AUIPC/JAL/JALR, branches, loads/stores,
  OP/OP-IMM; ECALL/EBREAK halt. No M/C extensions, interrupts,
  privilege modes, caches or floating point.
- **GPU** (`src/gpu_stream4.v`): 4 lanes x 16-bit streaming vector core.
  Ops: ADD, SUB, AND, OR, XOR, SHL1, SHR1. 4 elements per cycle.
- **Memory**: no RAM arrays. A 20-word ROM firmware
  (`src/firmware_rom.v`, source in `sw/rom_main.S`) launches the GPU
  kernel and polls for completion. A/B/C vectors live in 32x16-bit
  shift-register buffers loaded/read by the host over UART.
- **Host interface** (`src/soc_rom.v`, `src/uart.v`): UART 115200 8N1
  on `ui[0]` (RX) / `uo[0]` (TX). `uo[4]` GPU busy, `uo[5]` halted,
  `uo[6]` fault, `uio[7:0]` debug low byte (0x0D after a good run).

Generic-cell synthesis (Yosys, pre-PDK-mapping): whole top ~11,259 cells.

## Host protocol

| Command | Payload | Meaning |
|---|---|---|
| `A` | 64 bytes | Load A[0..31], little-endian 16-bit |
| `B` | 64 bytes | Load B[0..31] |
| `O` | 1 byte | Op: 0 ADD, 1 SUB, 2 AND, 3 OR, 4 XOR, 5 SHL1, 6 SHR1 |
| `R` | — | Run (release CPU from reset) |
| `S` | — | Read status byte: bit2 halted, bit1 fault, bit0 GPU busy |
| `C` | — | Read back C[0..31] as 64 bytes little-endian |

A/B buffers are consumed by a run; reload before running again.
See `sw/host_demo.py` for a working host script (pyserial).

## Verification

- RTL simulation: UART load -> ROM CPU -> GPU vector-add -> UART
  readback, all 32 results checked.
- `test/` contains a cocotb test doing the same through the
  Tiny Tapeout pins; it runs in the `test` GitHub Action.
- `gds` Action hardens with LibreLane on ihp-sg13cmos5l
  (synthesis, placement, CTS, routing, STA, DRC/LVS, precheck).

## Design history

v0.1 was an RV32I CPU + 8-lane 32-bit GPU with 12 KB behavioural
memory (~36k cells for the GPU alone) — too large for Tiny Tapeout
tiles. v0.2 shrank to RV32E + 4x16-bit GPU. v0.3 (this version)
replaced RAM with ROM firmware + host-loaded shift-register buffers.
