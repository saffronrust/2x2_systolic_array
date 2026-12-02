<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project implements a **2×2 INT4 Weight-Stationary Systolic Array** (`tt_um_systolic_array`) fabricated on GlobalFoundries 180 nm (GF 26f), paired with on-chip **Design-for-Test (DFT)** and **process-corner characterization** hardware:

1. **2×2 INT4 Weight-Stationary Systolic Array (`systolic_2x2.v`, `simple_pe.v`):**
   - Four Processing Elements (PEs) arranged in a 2×2 grid perform unsigned 4-bit multiply-accumulate (MAC) operations with 8-bit outputs.
   - Weights are shifted in over 2 clock cycles (`load_weight = 1`), followed by skewed activation streaming over 4 clock cycles (`load_weight = 0`) to produce a full 2×2 matrix product every 6 cycles.

2. **On-Chip Logic BIST (`lbist.v`):**
   - A 16-bit Galois LFSR (`0xACE1` seed, `0xB400` polynomial) drives pseudo-random weights and activations into the systolic array for 1,024 cycles while a 16-bit MISR compresses the outputs.
   - Asserts `bist_done` (`uio[3]`) when complete. The golden MISR signature is **`0xB827`** (low byte `0x27` when `col_select = 0`, high byte `0xB8` when `col_select = 1`), enabling automated $F_{\max}$ frequency sweeps on silicon.

3. **Triple 31-Stage Ring Oscillators (`ring_osc.v`):**
   - Three explicitly instantiated GlobalFoundries 180 nm 31-stage ring oscillators share a 16-bit binary divider ($\div 65{,}536$) routed to `ro_out` (`uio[5]`):
     - **`ro_sel = 2'b00` — Inverter (`clkinv_1`):** Balanced NMOS/PMOS drive baseline for overall silicon speed (SS / TT / FF).
     - **`ro_sel = 2'b01` — NOR2 (`nor2_1`):** Two stacked PMOS transistors in series (PMOS-limited).
     - **`ro_sel = 2'b10` — NAND2 (`nand2_1`):** Two stacked NMOS transistors in series (NMOS-limited).
   - Comparing $f_{\text{INV}}$ (overall speed) and the ratio $f_{\text{NOR2}} / f_{\text{NAND2}}$ (NMOS vs. PMOS drive skew) maps the die to **FF, TT, SS, FS, or SF** process corners.

## How to test

### Pinout Summary

| Pin | Signal | Direction | Description |
| :--- | :--- | :--- | :--- |
| `ui[3:0]` | `a_row0[3:0]` / `w_row0[3:0]` | In | Row 0 activation or weight nibble |
| `ui[7:4]` | `a_row1[3:0]` / `w_row1[3:0]` | In | Row 1 activation or weight nibble |
| `uo[7:0]` | `c_out[7:0]` / `bist_sig` | Out | Column 0/1 result (`bist_en=0`) or BIST signature low/high byte (`bist_en=1`) |
| `uio[0]` | `load_weight` | In | `1` = shift weights into PEs, `0` = stream activations |
| `uio[1]` | `col_select` | In | `0` = Col 0 / `bist_sig[7:0]`, `1` = Col 1 / `bist_sig[15:8]` |
| `uio[2]` | `bist_en` | In | `1` = enable 1,024-cycle Logic BIST |
| `uio[3]` | `bist_done` | Out | Asserts `1` when Logic BIST completes |
| `uio[4]` | `ro_en` | In | `1` = enable selected ring oscillator |
| `uio[5]` | `ro_out` | Out | Selected ring oscillator frequency divided by 65,536 |
| `uio[6]` | `ro_sel[0]` | In | Ring oscillator select bit 0 |
| `uio[7]` | `ro_sel[1]` | In | Ring oscillator select bit 1 (`00`=INV, `01`=NOR2, `10`=NAND2) |

### Running On-Silicon Bring-Up

1. **Matrix Multiplication:** Reset the chip (`rst_n = 0` for 3 cycles, then `1`), drive `uio[0] = 1` for 2 cycles to load the 2×2 weight matrix, then set `uio[0] = 0` and stream the skewed 2×2 activation matrix over 4 cycles while reading `uo_out` (`col_select = 0` for Col 0, `1` for Col 1).
2. **Logic BIST ($F_{\max}$ Sweep):** Set the clock to the target frequency, pulse `rst_n` low, then drive `uio[2] = 1`. Wait for `uio[3]` (`bist_done`) to go high and verify `uo_out == 0x27` (`uio[1] = 0`) and `uo_out == 0xB8` (`uio[1] = 1`) for the golden signature **`0xB827`**.
3. **Triple Ring Oscillator Characterization:** Stop the project clock, drive `uio[4] = 1` with `uio[7:6]` set to `00` (INV), `10` (NAND2), and `01` (NOR2) in turn, and measure the frequency on `uio[5]` using the RP2040/RP2350 hardware PWM edge counter. Multiply by `65,536` to obtain the raw 31-stage frequencies.

## External hardware

No external hardware is required beyond the standard Tiny Tapeout demo board (RP2040/RP2350).