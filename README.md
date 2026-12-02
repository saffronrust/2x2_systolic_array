![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# 2×2 INT4 Weight-Stationary Systolic Array (Tiny Tapeout)

A **2×2 unsigned INT4 weight-stationary systolic array** ASIC designed in Verilog for **Tiny Tapeout GF 26f** (GlobalFoundries 180 nm, `1×1` tile), complete with on-chip **Logic BIST** for at-speed $F_{max}$ testing and a **31-stage Ring Oscillator** for silicon characterization.

## Architecture Overview

The array is built from four identical Processing Elements (`simple_pe`) wired into a 2×2 grid (`systolic_2x2`) and wrapped for the Tiny Tapeout harness (`tt_um_systolic_array`):

* **Weight Loading (`uio_in[0] = 1`):** Shifts four 4-bit stationary weights into the grid from the left over 2 clock cycles via `ui_in[3:0]` (Row 0) and `ui_in[7:4]` (Row 1).
* **Matrix Multiplication (`uio_in[0] = 0`):** Streams skewed 4-bit activations horizontally left-to-right while accumulating 8-bit partial sums vertically top-to-bottom (`psum_out <= psum_in + (a_in * weight)`).
* **Output Multiplexing (`uio_in[1]`):** Selects whether Column 0 (`0`) or Column 1 (`1`) drives the 8 dedicated output pins (`uo_out[7:0]`).

* **Logic BIST (`src/lbist.v`):** 16-bit Galois LFSR (`0xACE1` seed, `0xB400` polynomial) drives pseudo-random weights and activations for 1,024 cycles at full clock speed, compressing both column outputs into a 16-bit MISR signature to verify silicon integrity and sweep $F_{max}$.
* **Ring Oscillator (`src/ring_osc.v`):** 31-stage gated inverting loop feeding a 16-bit divider ($\div 65{,}536$) to measure process corner and temperature drift on real silicon.

### Pinout

| Pin | Direction | Function |
| :--- | :--- | :--- |
| `ui_in[3:0]` | Input | Row 0 4-bit weight / activation |
| `ui_in[7:4]` | Input | Row 1 4-bit weight / activation |
| `uo_out[7:0]` | Output | Selected column or BIST byte |
| `uio[0]` | Input | `load_weight` (`1` = load, `0` = compute) |
| `uio[1]` | Input | `col_select` (Col 0/1 or BIST lo/hi) |
| `uio[2]` | Input | `bist_en` (`1` = run 1,024-cycle LBIST) |
| `uio[3]` | Output | `bist_done` (`1` = MISR signature ready) |
| `uio[4]` | Input | `ro_en` (`1` = enable ring oscillator) |
| `uio[5]` | Output | `ro_out` (RO frequency / 65,536) |
| `uio[7:6]` | Unused | Configured as inputs (`uio_oe = 0x28`) |

## Interactive Visualizer

An interactive, cycle-by-cycle visualizer of this 2×2 systolic array is included in the repository:
* Open [`docs/visualisation.html`](docs/visualisation.html) in any web browser to step through weight loading, skewed activation streaming, and partial-sum accumulation.

## Repository Structure

```text
├── docs/
│   ├── info.md                                # Tiny Tapeout project documentation
│   └── visualisation.html                     # Interactive cycle-by-cycle visualizer
├── src/
│   ├── lbist.v                                # 16-bit LFSR + MISR Logic BIST engine
│   ├── project.v                              # Top-level Tiny Tapeout wrapper (tt_um_systolic_array)
│   ├── ring_osc.v                             # 31-stage gated ring oscillator + divider
│   ├── simple_pe.v                            # Single INT4 weight-stationary Processing Element
│   └── systolic_2x2.v                         # 2×2 grid interconnect
├── test/
│   ├── Makefile                               # Simulation build rules
│   ├── tb.v                                   # Verilog testbench wrapper
│   └── test.py                                # cocotb test suite (systolic, LBIST, ring oscillator)
└── info.yaml                                  # Tiny Tapeout shuttle configuration
```

## Verification

Run the `cocotb` test suite locally inside `test/`:

```bash
cd test
make
```

The testbench verifies:
1. **Basic matrix multiplication:** `[[1,2],[3,4]] × [[5,6],[7,8]] = [[19,22],[43,50]]`.
2. **Max-value boundary:** All `8`s × all `15`s = `240` (no 8-bit overflow).
3. **Back-to-back runs without reset:** Max-value matrix immediately followed by an all-zero matrix.
4. **20 randomized 2×2 matrices:** Fixed seed (`42`) for reproducible CI runs.
5. **Logic BIST:** Runs 1,024 cycles, checks `bist_done`, and matches the hardware MISR signature against a bit-exact Python golden model (prints the golden `0xB827` signature for silicon bring-up).
6. **Ring Oscillator:** Verifies `ro_out` stays `0` when disabled and toggles cleanly when `ro_en = 1` (skipped in zero-delay gate-level simulation).

## Silicon Bring-Up Plan

When the fabricated GF 26f board arrives:
1. **Smoke test:** Run `test_systolic_suite` vectors over MicroPython to confirm basic arithmetic.
2. **Digit classifier:** Upload `digit_model.json` and `main.py` via `mpremote` and run live inference from `draw_client.py`.
3. **$F_{max}$ sweep:** Step the demo board clock frequency upward while running `bist_en = 1` until the 16-bit MISR signature diverges from the golden simulation value.
4. **Process characterization:** Enable `ro_en = 1`, count `ro_out` edges over 1 second on the RP2040/RP2350, and multiply by `65536` to find the die's ring oscillator frequency.

## Documentation

For full cycle-by-cycle testing instructions, see [`docs/info.md`](docs/info.md).

## What is Tiny Tapeout?

Tiny Tapeout is an educational project that aims to make it easier and cheaper than ever to get your digital and analog designs manufactured on a real chip. To learn more, visit [tinytapeout.com](https://tinytapeout.com).
