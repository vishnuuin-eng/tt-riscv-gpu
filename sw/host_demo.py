#!/usr/bin/env python3
"""Host demo for the Tiny Tapeout RISC-V CPU + GPU chip.

Usage: python3 host_demo.py /dev/ttyUSB0 [op]
op: 0 ADD 1 SUB 2 AND 3 OR 4 XOR 5 SHL1 6 SHR1 (default 0)
Requires pyserial.
"""
import struct
import sys
import time

import serial

OPS = {0: lambda a, b: a + b, 1: lambda a, b: a - b, 2: lambda a, b: a & b,
       3: lambda a, b: a | b, 4: lambda a, b: a ^ b,
       5: lambda a, b: a << 1, 6: lambda a, b: a >> 1}


def main():
    port = sys.argv[1] if len(sys.argv) > 1 else "/dev/ttyUSB0"
    op = int(sys.argv[2]) if len(sys.argv) > 2 else 0
    a = [i + 1 for i in range(32)]
    b = [2 * i for i in range(32)]
    with serial.Serial(port, 115200, timeout=2) as ser:
        ser.write(b"A" + struct.pack("<32H", *a))
        ser.write(b"B" + struct.pack("<32H", *b))
        ser.write(b"O" + bytes([op]))
        ser.write(b"R")
        time.sleep(0.05)
        ser.write(b"S")
        status = ser.read(1)
        print("status:", status.hex() if status else "timeout")
        ser.write(b"C")
        data = ser.read(64)
    c = list(struct.unpack("<32H", data)) if len(data) == 64 else []
    expected = [OPS[op](x, y) & 0xFFFF for x, y in zip(a, b)]
    print("C:", c)
    print("PASS" if c == expected else f"FAIL, expected {expected}")


if __name__ == "__main__":
    main()
