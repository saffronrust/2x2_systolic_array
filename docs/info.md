<!---
This file is used to generate your project datasheet. Please fill in the information below and delete any unused sections.
-->

## How it works

This project implements a **2×2 INT4 Weight-Stationary Systolic Array** with built-in **Design-for-Test (DFT)** and silicon characterization hardware, designed for matrix multiplication and an 8×8 handwritten digit classifier.

### 2×2 Systolic Array (`systolic_2x2.v`, `simple_pe.v`)
Four Processing Elements (PEs) are arranged in a 2×2 grid. Each PE stores a 4-bit unsigned weight (`0..15`), multiplies it by an incoming 4-bit unsigned activation (`0..15`), and adds the 8-bit partial sum arriving from the PE above (`psum_out <= psum_in + (a_in * weight)`).

A complete 2×2 matrix multiplication takes **6 clock cycles**:
1. **Load Weights (2 cycles, `uio_in[0] = 1`):** Shift the right column weights, then the left column weights into `ui_in[3:0]` (Row 0) and `ui_in[7:4]` (Row 1).
2. **Stream Activations (4 cycles, `uio_in[0] = 0`):** Feed skewed activations across `ui_in` while reading the 8-bit column outputs on `uo_out[7:0]`. Use `uio_in[1]` (`col_select`) to select Column 0 (`0`) or Column 1 (`1`).

### Logic BIST (`lbist.v`)
To verify the array at full clock speed and measure real-world $F_{max}$ during silicon bring-up, asserting `bist_en` (`uio_in[2] = 1`) activates an on-chip **Logic Built-In Self-Test**:
* A 16-bit maximal-length Galois LFSR (seed `0xACE1`, taps `0xB400`) drives pseudo-random activations and `load_weight` signals into the systolic array for **1,024 clock cycles**.
* A 16-bit Multiple-Input Signature Register (MISR) compresses both 8-bit column outputs every cycle.
* After 1,024 cycles, `bist_done` (`uio_out[3]`) goes high and freezes the 16-bit signature. `uo_out[7:0]` outputs the lower byte when `col_select = 0` and the upper byte when `col_select = 1`.

### Ring Oscillator (`ring_osc.v`)
A 31-stage inverting ring oscillator (30 inverters + 1 gating NAND2) is included to characterize the die's process corner and temperature sensitivity. When `ro_en` (`uio_in[4]`) is `0`, the loop is gated off for zero dynamic power. When `ro_en` is `1`, the oscillator drives a 16-bit asynchronous divider ($\div 65{,}536$) routed to `ro_out` (`uio_out[5]`).

## How to test

### 1. Normal Matrix Multiplication
1. Keep `bist_en = 0` (`uio_in[2]`) and `ro_en = 0` (`uio_in[4]`), then pulse `rst_n` low.
2. Set `load_weight = 1` (`uio_in[0] = 1`) and clock in the right weight column followed by the left weight column on `ui_in` (Row 0 on `[3:0]`, Row 1 on `[7:4]`).
3. Set `load_weight = 0` and stream the skewed activation matrix across `ui_in` over 4 clock cycles, reading `c00` and `c10` with `col_select = 0`, and `c01` and `c11` with `col_select = 1`.

### 2. At-Speed Logic BIST ($F_{max}$ Characterization)
1. Set `bist_en = 1` (`uio_in[2] = 1`) and `col_select = 0` (`uio_in[1] = 0`).
2. Run the project clock for at least 1,024 cycles until `bist_done` (`uio_out[3]`) goes high.
3. Read the low signature byte from `uo_out[7:0]` (expected: **`0x27`**), set `col_select = 1`, and read the high signature byte (expected: **`0xB8`**).
4. Verify the combined 16-bit signature matches the golden value **`0xB827`**. Step the demo board clock frequency upward until the signature diverges from `0xB827` to find silicon $F_{max}$.

### 3. Ring Oscillator Measurement
1. Set `ro_en = 1` (`uio_in[4] = 1`).
2. Measure the frequency of `ro_out` (`uio_out[5]`) using the demo board's RP2040/RP2350 or an oscilloscope, and multiply by `65536` to compute the raw 31-stage oscillation frequency.
3. Set `ro_en = 0` when finished.

## External hardware

No external hardware is required—all testing, Logic BIST $F_{max}$ sweeps, ring oscillator frequency counting, and handwritten digit classification can be driven directly by the Tiny Tapeout demo board's onboard RP2040/RP2350 microcontroller.