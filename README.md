![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# 2×2 INT4 Weight-Stationary Systolic Array (Tiny Tapeout GF 26f)

A **2×2 INT4 weight-stationary systolic array** designed for the **Tiny Tapeout GF 26f** shuttle (GlobalFoundries 180 nm), featuring on-chip **Logic BIST** for $F_{\max}$ sweeps and **three 31-stage Ring Oscillators** for NMOS/PMOS process-corner characterization.

## Features

* **2×2 INT4 Systolic Array (`src/systolic_2x2.v`, `src/simple_pe.v`):** Unsigned 4-bit MACs with 8-bit outputs; completes a full 2×2 matrix product every 6 clock cycles.
* **On-Chip Logic BIST (`src/lbist.v`):** 1,024-cycle 16-bit LFSR/MISR self-test with golden signature **`0xB827`** for automated $F_{\max}$ characterization.
* **Triple 31-Stage Ring Oscillators (`src/ring_osc.v`):** Selectable `INV`, `NAND2`, and `NOR2` rings sharing a `÷ 65,536` divider to map dies to FF, TT, SS, FS, or SF corners.

## Documentation

Open [`docs/visualisation.html`](docs/visualisation.html) in any browser to step cycle-by-cycle through weight loading, skewed activation streaming, and partial-sum accumulation.

For the full hardware datasheet, pinout, and silicon bring-up plan, refer to [`docs/info.md`](docs/info.md).

## Repository Structure

```text
├── docs/
│   ├── info.md              # Tiny Tapeout datasheet (architecture, pinout, bring-up)
│   └── visualisation.html   # Interactive cycle-by-cycle visualizer
├── src/
│   ├── lbist.v              # 16-bit LFSR + MISR Logic BIST engine
│   ├── project.v            # Top-level Tiny Tapeout wrapper (tt_um_systolic_array)
│   ├── ring_osc.v           # Triple 31-stage gated ring oscillators + divider
│   ├── simple_pe.v          # Single INT4 weight-stationary Processing Element
│   └── systolic_2x2.v       # 2×2 grid interconnect
├── test/
│   ├── Makefile             # Simulation build rules
│   ├── tb.v                 # Verilog testbench wrapper
│   └── test.py              # cocotb test suite (systolic, LBIST, ring oscillator)
└── info.yaml                # Tiny Tapeout shuttle configuration
```

## Verification

Run the `cocotb` test suite locally:

```bash
cd test
make
```

The testbench verifies:
1. **Basic matrix multiplication:** `[[1,2],[3,4]] × [[5,6],[7,8]] = [[19,22],[43,50]]`.
2. **Max-value boundary:** All `8`s × all `15`s = `240` (no 8-bit overflow).
3. **Back-to-back runs without reset:** Max-value matrix immediately followed by an all-zero matrix.
4. **20 randomized 2×2 matrices:** Fixed seed (`42`) for reproducible CI runs.
5. **Logic BIST:** Runs 1,024 cycles, checks `bist_done`, and matches the hardware MISR signature (`0xB827`) against a bit-exact Python golden model.
6. **Triple Ring Oscillators:** Sweeps `ro_sel` (`00` = INV, `10` = NAND2, `01` = NOR2) using staggered simulation delays (`#1`, `#2`, `#3`) to verify `INV > NAND2 > NOR2 >= 2` transitions, then confirms toggling stops when `ro_en = 0` (skipped in gate-level simulation).

## What is Tiny Tapeout?

Tiny Tapeout is an educational project that aims to make it easier and cheaper than ever to get your digital and analog designs manufactured on a real chip. To learn more, visit [tinytapeout.com](https://tinytapeout.com).