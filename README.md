![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# 2×2 INT4 Weight-Stationary Systolic Array (Tiny Tapeout)

A **2×2 INT4 Weight-Stationary Systolic Array** designed for the **Tiny Tapeout GF 26f** shuttle (GlobalFoundries 180 nm), featuring on-chip **Logic BIST** for $F_{\max}$ characterization, **three 31-stage Ring Oscillators** (Inverter, NAND2, NOR2) for NMOS/PMOS process-corner mapping.

## Architecture Overview

The array is built from four identical Processing Elements (`simple_pe`) wired into a 2×2 grid (`systolic_2x2`) and wrapped for the Tiny Tapeout harness (`tt_um_systolic_array`):

* **Weight Loading (`uio_in[0] = 1`):** Shifts four 4-bit stationary weights into the grid from the left over 2 clock cycles via `ui_in[3:0]` (Row 0) and `ui_in[7:4]` (Row 1).
* **Matrix Multiplication (`uio_in[0] = 0`):** Streams skewed 4-bit activations horizontally left-to-right while accumulating 8-bit partial sums vertically top-to-bottom (`psum_out <= psum_in + (a_in * weight)`).
* **Output Multiplexing (`uio_in[1]`):** Selects whether Column 0 (`0`) or Column 1 (`1`) drives the 8 dedicated output pins (`uo_out[7:0]`).

* **Logic BIST (`src/lbist.v`):** 16-bit Galois LFSR (`0xACE1` seed, `0xB400` polynomial) drives pseudo-random weights and activations for 1,024 cycles at full clock speed, compressing both column outputs into a 16-bit MISR signature to verify silicon integrity and sweep $F_{max}$.
* **Triple 31-Stage Ring Oscillators (`src/ring_osc.v`):** Explicitly instantiated GF180MCU standard cells sharing a 16-bit binary divider ($\div 65{,}536$) on `uio[5]`, selected via `uio[7:6]` (`ro_sel`):
  - `2'b00` — **Inverter (`clkinv_1`)**: Balanced NMOS/PMOS baseline (FF / TT / SS).
  - `2'b01` — **NOR2 (`nor2_1`)**: Stacked PMOS (PMOS-limited).
  - `2'b10` — **NAND2 (`nand2_1`)**: Stacked NMOS (NMOS-limited).

### Pinout

| Pin | Signal | Dir | Function |
| :--- | :--- | :--- | :--- |
| `ui[3:0]` | `a_row0[3:0]` / `w_row0[3:0]` | In | Row 0 activation / weight nibble |
| `ui[7:4]` | `a_row1[3:0]` / `w_row1[3:0]` | In | Row 1 activation / weight nibble |
| `uo[7:0]` | `c_out[7:0]` / `bist_sig` | Out | Matmul output (`bist_en=0`) or BIST signature byte (`bist_en=1`) |
| `uio[0]` | `load_weight` | In | `1` = load weights, `0` = stream activations |
| `uio[1]` | `col_select` | In | `0` = Col 0 / `bist_sig[7:0]`, `1` = Col 1 / `bist_sig[15:8]` |
| `uio[2]` | `bist_en` | In | `1` = run 1,024-cycle Logic BIST |
| `uio[3]` | `bist_done` | Out | High when Logic BIST completes |
| `uio[4]` | `ro_en` | In | `1` = enable selected ring oscillator |
| `uio[5]` | `ro_out` | Out | Ring oscillator output divided by 65,536 |
| `uio[6]` | `ro_sel[0]` | In | Ring oscillator select bit 0 |
| `uio[7]` | `ro_sel[1]` | In | Ring oscillator select bit 1 (`00`=INV, `01`=NOR2, `10`=NAND2) |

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
6. **Triple Ring Oscillators:** Cycles `ro_sel` (`uio[7:6]`) through all three 31-stage oscillators (`00` = INV, `10` = NAND2, `01` = NOR2) using staggered simulation delays (`#1`, `#2`, `#3`) to verify `INV > NAND2 > NOR2 >= 2` transitions on `ro_out`, then confirms toggling stops cleanly when `ro_en = 0` (skipped in gate-level simulation).

## Silicon Bring-Up Plan

When the fabricated GF 26f board arrives:
1. **Smoke test:** Run `test_systolic_suite` vectors over MicroPython to confirm basic arithmetic.
2. **$F_{max}$ sweep:** Step the demo board clock frequency upward while running `bist_en = 1` until the 16-bit MISR signature diverges from the golden simulation value.
3. **Process characterization:** Enable `ro_en = 1` and sweep `ro_sel` (`uio[7:6]`) across `00` (Inverter), `10` (NAND2), and `01` (NOR2). Count `ro_out` edges over 1 second using the RP2040/RP2350 hardware PWM edge counter, multiply by `65,536` to get the raw 31-stage frequencies, and use $f_{\text{INV}}$ (overall speed) and the $f_{\text{NOR2}} / f_{\text{NAND2}}$ ratio (PMOS vs. NMOS skew) to map the die to FF, TT, SS, FS, or SF process corners.

## Documentation

See [`docs/info.md`](docs/info.md).

## What is Tiny Tapeout?

Tiny Tapeout is an educational project that aims to make it easier and cheaper than ever to get your digital and analog designs manufactured on a real chip. To learn more, visit [tinytapeout.com](https://tinytapeout.com).
