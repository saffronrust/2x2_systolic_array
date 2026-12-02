import os
import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, ClockCycles


async def reset_dut(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def run_2x2_matmul(dut, A, W):
    """Drives one 2x2 matrix multiply (bist_en=0, ro_en=0) and returns [[c00,c01],[c10,c11]]."""
    # Phase 1: Load Weights (uio_in[0] = 1)
    dut.uio_in.value = 0b0000_0001
    dut.ui_in.value = (W[1][1] << 4) | W[0][1]  # Tick 1: Right col
    await RisingEdge(dut.clk)
    dut.ui_in.value = (W[1][0] << 4) | W[0][0]  # Tick 2: Left col
    await RisingEdge(dut.clk)

    # Phase 2: Stream Skewed Activations (uio_in[0] = 0)
    dut.uio_in.value = 0b0000_0000
    dut.ui_in.value = A[0][0]                   # Tick 3
    await RisingEdge(dut.clk)

    dut.ui_in.value = (A[0][1] << 4) | A[1][0]  # Tick 4 -> c00 on Col 0
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    c00 = int(dut.uo_out.value)

    dut.ui_in.value = A[1][1] << 4              # Tick 5 -> c10 on Col 0, c01 on Col 1
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    c10 = int(dut.uo_out.value)
    dut.uio_in.value = 0b0000_0010              # col_select = 1
    await Timer(1, unit="ns")
    c01 = int(dut.uo_out.value)

    dut.ui_in.value = 0                         # Tick 6 -> c11 on Col 1
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    c11 = int(dut.uo_out.value)

    dut.uio_in.value = 0b0000_0000
    return [[c00, c01], [c10, c11]]


def expected_2x2(A, W):
    return [
        [
            (A[0][0] * W[0][0] + A[0][1] * W[1][0]) & 0xFF,
            (A[0][0] * W[0][1] + A[0][1] * W[1][1]) & 0xFF,
        ],
        [
            (A[1][0] * W[0][0] + A[1][1] * W[1][0]) & 0xFF,
            (A[1][0] * W[0][1] + A[1][1] * W[1][1]) & 0xFF,
        ],
    ]


def python_lbist_golden():
    """Bit-exact Python model of lbist.v + systolic_2x2.v over 1,024 cycles."""
    lfsr = 0xACE1
    misr = 0x0000

    # PE state: (weight, a_out, psum_out)
    w00 = a00 = p00 = 0
    w01 = a01 = p01 = 0
    w10 = a10 = p10 = 0
    w11 = a11 = p11 = 0

    for _ in range(1024):
        ui = lfsr & 0xFF
        lw = (lfsr >> 8) & 1
        a_r0 = ui & 0xF
        a_r1 = (ui >> 4) & 0xF

        # Capture pre-edge column outputs into MISR
        misr_next = ((misr >> 1) ^ (0xB400 if (misr & 1) else 0)) ^ ((p11 << 8) | p10)
        lfsr_next = (lfsr >> 1) ^ (0xB400 if (lfsr & 1) else 0)

        # Update all 4 PEs simultaneously
        if lw:
            nw00, na00, np00 = a_r0, a_r0, 0
            nw01, na01, np01 = a00, a00, 0
            nw10, na10, np10 = a_r1, a_r1, 0
            nw11, na11, np11 = a10, a10, 0
        else:
            nw00, na00, np00 = w00, a_r0, (a_r0 * w00) & 0xFF
            nw01, na01, np01 = w01, a00, (a00 * w01) & 0xFF
            nw10, na10, np10 = w10, a_r1, (p00 + a_r1 * w10) & 0xFF
            nw11, na11, np11 = w11, a10, (p01 + a10 * w11) & 0xFF

        w00, a00, p00 = nw00, na00, np00
        w01, a01, p01 = nw01, na01, np01
        w10, a10, p10 = nw10, na10, np10
        w11, a11, p11 = nw11, na11, np11
        lfsr, misr = lfsr_next, misr_next

    return misr


@cocotb.test()
async def test_systolic_suite(dut):
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())
    await reset_dut(dut)

    # 1. Basic math
    A = [[1, 2], [3, 4]]
    W = [[5, 6], [7, 8]]
    got = await run_2x2_matmul(dut, A, W)
    assert got == [[19, 22], [43, 50]], f"Basic math failed: got {got}"

    # 2. Max-value boundary (2 * 8 * 15 = 240)
    A_max = [[8, 8], [8, 8]]
    W_max = [[15, 15], [15, 15]]
    got = await run_2x2_matmul(dut, A_max, W_max)
    assert got == [[240, 240], [240, 240]], f"Max boundary failed: got {got}"

    # 3. Back-to-back zero matrix without reset
    Z = [[0, 0], [0, 0]]
    got = await run_2x2_matmul(dut, Z, Z)
    assert got == [[0, 0], [0, 0]], f"Back-to-back zero failed: got {got}"

    # 4. 20 randomized 2x2 matrices
    rng = random.Random(42)
    for idx in range(20):
        A_r = [[rng.randint(0, 8) for _ in range(2)] for _ in range(2)]
        W_r = [[rng.randint(0, 15) for _ in range(2)] for _ in range(2)]
        got = await run_2x2_matmul(dut, A_r, W_r)
        exp = expected_2x2(A_r, W_r)
        assert got == exp, f"Random test {idx} failed: got {got}, expected {exp}"


@cocotb.test()
async def test_lbist(dut):
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())
    await reset_dut(dut)

    # Enable LBIST (uio_in[2] = 1, col_select = 0, ro_en = 0)
    dut.uio_in.value = 0b0000_0100
    for _ in range(1024):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    bist_done = (int(dut.uio_out.value) >> 3) & 1
    assert bist_done == 1, "Expected bist_done (uio_out[3]) to be 1 after 1024 cycles"

    sig_lo = int(dut.uo_out.value)
    dut.uio_in.value = 0b0000_0110  # col_select = 1 for upper byte
    await Timer(1, unit="ns")
    sig_hi = int(dut.uo_out.value)

    hw_sig = (sig_hi << 8) | sig_lo
    golden_sig = python_lbist_golden()
    dut._log.info(f"Golden LBIST signature: 0x{golden_sig:04X} (HW: 0x{hw_sig:04X})")
    assert hw_sig == golden_sig, f"LBIST mismatch: HW=0x{hw_sig:04X}, expected=0x{golden_sig:04X}"

    # Confirm disabling bist_en clears bist_done
    dut.uio_in.value = 0b0000_0000
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert ((int(dut.uio_out.value) >> 3) & 1) == 0, "Expected bist_done to clear when bist_en=0"


@cocotb.test()
async def test_ring_oscillator(dut):
    if os.environ.get("GATES") == "yes":
        dut._log.info("Skipping RO toggle count in gate-level sim (full 16-bit divider)")
        return

    clock = Clock(dut.clk, 10, unit="ns")
    cocotb.start_soon(clock.start())

    # Reset
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    async def count_ro_transitions(uio_val, cycles=200):
        dut.uio_in.value = uio_val
        prev = (int(dut.uio_out.value) >> 5) & 1
        transitions = 0
        for _ in range(cycles):
            await RisingEdge(dut.clk)
            cur = (int(dut.uio_out.value) >> 5) & 1
            if cur != prev:
                transitions += 1
                prev = cur
        return transitions

    # 1. Inverter RO (ro_en=1, ro_sel=2'b00 -> 0b0001_0000)
    inv_trans = await count_ro_transitions(0b0001_0000)
    dut._log.info(f"Inverter RO transitions: {inv_trans}")

    # 2. NAND2 RO (ro_en=1, ro_sel=2'b10 -> 0b1001_0000)
    nand_trans = await count_ro_transitions(0b1001_0000)
    dut._log.info(f"NAND2 RO transitions: {nand_trans}")

    # 3. NOR2 RO (ro_en=1, ro_sel=2'b01 -> 0b0101_0000)
    nor_trans = await count_ro_transitions(0b0101_0000)
    dut._log.info(f"NOR2 RO transitions: {nor_trans}")

    assert inv_trans > nand_trans > nor_trans >= 2, (
        f"Expected INV ({inv_trans}) > NAND2 ({nand_trans}) > NOR2 ({nor_trans}) >= 2"
    )

    # 4. Turn off RO and verify it stops toggling
    dut.uio_in.value = 0b0000_0000
    await ClockCycles(dut.clk, 2)
    off_trans = await count_ro_transitions(0b0000_0000, cycles=20)
    assert off_trans == 0, f"RO kept toggling while disabled (transitions={off_trans})"