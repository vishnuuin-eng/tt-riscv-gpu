import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

BAUD_DIV = 174  # 20 MHz / 115200


async def send_byte(dut, byte):
    dut.ui_in.value = 0  # start bit on ui[0]
    await ClockCycles(dut.clk, BAUD_DIV)
    for i in range(8):
        dut.ui_in.value = (byte >> i) & 1
        await ClockCycles(dut.clk, BAUD_DIV)
    dut.ui_in.value = 1  # stop bit
    await ClockCycles(dut.clk, BAUD_DIV)


async def recv_byte(dut):
    await FallingEdge(dut.uart_tx)  # start bit on uo[0] (other bits static)
    await ClockCycles(dut.clk, BAUD_DIV + BAUD_DIV // 2)
    value = 0
    for i in range(8):
        value |= (int(dut.uo_out.value) & 1) << i
        await ClockCycles(dut.clk, BAUD_DIV)
    return value


@cocotb.test()
async def test_vector_add(dut):
    clock = Clock(dut.clk, 50, unit="ns")  # 20 MHz
    cocotb.start_soon(clock.start())
    dut.ena.value = 1
    dut.ui_in.value = 1
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)

    a = [i + 1 for i in range(32)]
    b = [2 * i for i in range(32)]
    await send_byte(dut, ord("A"))
    for v in a:
        await send_byte(dut, v & 0xFF)
        await send_byte(dut, v >> 8)
    await send_byte(dut, ord("B"))
    for v in b:
        await send_byte(dut, v & 0xFF)
        await send_byte(dut, v >> 8)
    await send_byte(dut, ord("O"))
    await send_byte(dut, 0)  # ADD
    await send_byte(dut, ord("R"))

    for _ in range(100000):
        await ClockCycles(dut.clk, 10)
        if (int(dut.uo_out.value) >> 5) & 1:  # HALTED
            break
    assert (int(dut.uo_out.value) >> 5) & 1, "CPU did not halt"
    assert int(dut.uio_out.value) == 0x0D, "debug low byte != 0x0D"

    # Read back C; first byte races with the command, so receive in parallel.
    recv_task = cocotb.start_soon(recv_byte(dut))
    await send_byte(dut, ord("C"))
    data = [await recv_task]
    for _ in range(63):
        data.append(await recv_byte(dut))
    c = [data[2 * i] | (data[2 * i + 1] << 8) for i in range(32)]
    assert c == [x + y for x, y in zip(a, b)], f"C mismatch: {c}"
