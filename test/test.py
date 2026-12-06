# SPDX-FileCopyrightText: © 2026
# SPDX-License-Identifier: Apache-2.0
#
# cocotb tests for tt_um_sram_fifo (RTL and gate level).

import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

CMD_LO, CMD_PUSH, CMD_POP, CMD_CLR = 0, 1, 2, 3
CAPACITY = 516  # 512 in the SRAM + 4 in the output buffer


class Host:
    """Drives the byte protocol described in src/project.v."""

    def __init__(self, dut):
        self.dut = dut
        self.sel = 0

    def _drive(self, stb, cmd):
        self.dut.uio_in.value = (self.sel << 3) | (cmd << 1) | stb

    async def cmd(self, cmd, data=0):
        self.dut.ui_in.value = data
        self._drive(0, cmd)
        await ClockCycles(self.dut.clk, 2)
        self._drive(1, cmd)
        await ClockCycles(self.dut.clk, 4)
        self._drive(0, cmd)
        await ClockCycles(self.dut.clk, 4)

    async def push(self, word):
        await self.cmd(CMD_LO, word & 0xFF)
        await self.cmd(CMD_PUSH, (word >> 8) & 0xFF)

    async def pop(self):
        await self.cmd(CMD_POP)
        await ClockCycles(self.dut.clk, 6)  # let the output buffer refill

    async def show(self, sel):
        self.sel = sel
        self._drive(0, 0)
        await ClockCycles(self.dut.clk, 1)
        return int(self.dut.uo_out.value)

    async def head(self):
        lo = await self.show(0)
        hi = await self.show(1)
        return (hi << 8) | lo

    async def level(self):
        lo = await self.show(2)
        hi = await self.show(3)
        return (hi << 8) | lo

    def full(self):
        return (int(self.dut.uio_out.value) >> 5) & 1

    def empty(self):
        return (int(self.dut.uio_out.value) >> 6) & 1

    def err(self):
        return (int(self.dut.uio_out.value) >> 7) & 1


async def start(dut):
    cocotb.start_soon(Clock(dut.clk, 20, units="ns").start())  # 50 MHz
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)
    return Host(dut)


@cocotb.test()
async def test_reset_state(dut):
    h = await start(dut)
    assert int(dut.uio_oe.value) == 0xE0
    assert h.empty() == 1 and h.full() == 0 and h.err() == 0
    assert await h.head() == 0
    assert await h.level() == 0


@cocotb.test()
async def test_push_pop_order(dut):
    h = await start(dut)
    words = [random.getrandbits(16) for _ in range(10)]
    for w in words:
        await h.push(w)
    await ClockCycles(dut.clk, 10)
    assert h.empty() == 0
    # 4 words sit in the output buffer, the rest in the SRAM
    assert await h.level() == len(words) - 4, "SRAM level"
    for i, w in enumerate(words):
        got = await h.head()
        assert got == w, f"word {i}: got {got:04x}, expected {w:04x}"
        await h.pop()
    assert h.empty() == 1
    assert h.err() == 0


@cocotb.test()
async def test_pop_empty_sets_err(dut):
    h = await start(dut)
    await h.pop()
    assert h.err() == 1
    await h.cmd(CMD_CLR)
    assert h.err() == 0


@cocotb.test()
async def test_interleaved(dut):
    h = await start(dut)
    ref = []
    random.seed(5)
    for _ in range(200):
        if ref and random.random() < 0.45:
            got = await h.head()
            assert got == ref[0], f"got {got:04x}, expected {ref[0]:04x}"
            ref.pop(0)
            await h.pop()
        else:
            w = random.getrandbits(16)
            ref.append(w)
            await h.push(w)
    while ref:
        assert await h.head() == ref.pop(0)
        await h.pop()
    assert h.empty() == 1 and h.err() == 0


@cocotb.test()
async def test_fill_and_drain(dut):
    h = await start(dut)
    words = [(i * 0x9E37 + 0x1234) & 0xFFFF for i in range(CAPACITY)]
    for w in words:
        assert h.full() == 0
        await h.push(w)
    await ClockCycles(dut.clk, 10)
    assert h.full() == 1, "FULL after 516 words"
    assert await h.level() == 512
    assert h.err() == 0

    await h.push(0xDEAD)  # dropped
    assert h.err() == 1
    await h.cmd(CMD_CLR)

    for i, w in enumerate(words):
        got = await h.head()
        assert got == w, f"word {i}: got {got:04x}, expected {w:04x}"
        await h.pop()
    assert h.empty() == 1
    assert h.err() == 0
