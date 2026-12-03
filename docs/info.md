<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project implements a **2×2 INT4 Weight-Stationary Systolic Array** (`tt_um_systolic_array`) on GlobalFoundries 180 nm (GF 26f), paired with on-chip **Design-for-Test (DFT)** and **process-corner characterization** hardware:

1. **2×2 INT4 Weight-Stationary Systolic Array (`systolic_2x2.v`, `simple_pe.v`)**
   * Four Processing Elements (PEs) perform unsigned 4-bit multiply-accumulate (MAC) operations (`psum_out <= psum_in + a_in * weight`) with 8-bit outputs.
   * **Weight loading (`uio[0] = 1`):** Shifts four 4-bit weights into the grid over 2 cycles via `ui[3:0]` (Row 0) and `ui[7:4]` (Row 1).
   * **Matrix multiplication (`uio[0] = 0`):** Streams skewed 4-bit activations over 4 cycles to produce a full 2×2 product every 6 cycles, with `uio[1]` (`col_select`) multiplexing Column 0 or Column 1 onto `uo[7:0]`.

2. **On-Chip Logic BIST (`lbist.v`)**
   * A 16-bit Galois LFSR (`0xACE1` seed, `0xB400` polynomial) drives pseudo-random weights and activations for 1,024 cycles while a 16-bit MISR compresses both column outputs.
   * Asserts `bist_done` (`uio[3]`) on completion. The golden MISR signature is **`0xB827`** (`0x27` when `col_select = 0`, `0xB8` when `col_select = 1`), enabling automated $F_{\max}$ sweeps on silicon.

3. **Triple 31-Stage Ring Oscillators (`ring_osc.v`)**
   * Three explicitly instantiated GF180MCU 31-stage ring oscillators share a 16-bit binary divider (`÷ 65,536`) routed to `ro_out` (`uio[5]`):
     * **`ro_sel = 2'b00` — Inverter (`clkinv_1`):** Balanced NMOS/PMOS baseline for overall speed (SS / TT / FF).
     * **`ro_sel = 2'b01` — NOR2 (`nor2_1`):** Stacked PMOS transistors (PMOS-limited).
     * **`ro_sel = 2'b10` — NAND2 (`nand2_1`):** Stacked NMOS transistors (NMOS-limited).
   * Comparing $f_{\text{INV}}$ (speed) and $f_{\text{NOR2}} / f_{\text{NAND2}}$ (NMOS/PMOS skew) maps the die to **FF, TT, SS, FS, or SF** process corners.

## How to test

### Pinout

| Pin | Signal | Dir | Description |
| :--- | :--- | :--- | :--- |
| `ui[3:0]` | `a_row0[3:0]` / `w_row0[3:0]` | In | Row 0 activation or weight nibble |
| `ui[7:4]` | `a_row1[3:0]` / `w_row1[3:0]` | In | Row 1 activation or weight nibble |
| `uo[7:0]` | `c_out[7:0]` / `bist_sig` | Out | Column 0/1 result (`bist_en=0`) or BIST signature byte (`bist_en=1`) |
| `uio[0]` | `load_weight` | In | `1` = shift weights into PEs, `0` = stream activations |
| `uio[1]` | `col_select` | In | `0` = Col 0 / `bist_sig[7:0]`, `1` = Col 1 / `bist_sig[15:8]` |
| `uio[2]` | `bist_en` | In | `1` = enable 1,024-cycle Logic BIST |
| `uio[3]` | `bist_done` | Out | High when Logic BIST completes |
| `uio[4]` | `ro_en` | In | `1` = enable selected ring oscillator |
| `uio[5]` | `ro_out` | Out | Selected ring oscillator frequency divided by 65,536 |
| `uio[7:6]` | `ro_sel[1:0]` | In | `00` = INV, `01` = NOR2, `10` = NAND2, `11` = OFF |

### Silicon Bring-Up Plan

| Test Mode | Control Pins (`uio`) | Procedure & Pass Criteria |
| :--- | :--- | :--- |
| **Matmul Smoke Test** | `uio[2]=0`, `uio[4]=0`, `uio[0]=1→0` | Pulse `rst_n` low for 3 cycles, load 2×2 weights (2 cycles), stream skewed activations (4 cycles), and verify `uo[7:0]` against `test_systolic_suite` vectors. |
| **Logic BIST ($F_{\max}$)** | `uio[2]=1`, `uio[1]=0→1` | Set target clock, pulse `rst_n` low, assert `bist_en`. Wait for `uio[3]=1` and verify `0x27` (`col_select=0`) and `0xB8` (`col_select=1`) for **`0xB827`**. Sweep clock upward until signature diverges. |
| **Process Corner (RO)** | `uio[4]=1`, `uio[7:6]=00,10,01` | Stop project clock. Count `uio[5]` rising edges over 1 s per oscillator via RP2040/RP2350 hardware PWM counter, multiply by `65,536`, and classify die against TT baselines below. |

#### Expected Post-P&R Ring Oscillator Baselines (`gf180mcu_fd_sc_mcu7t5v0`)

Extracted from post-route SPEF net capacitances (`INV = 0.75 fF`, `NAND2 = 0.77 fF`, `NOR2 = 0.67 fF`) and 2D Liberty slew/load lookup:

| Corner | `INV` (`clkinv_1`) | `NAND2` (`nand2_1`) | `NOR2` (`nor2_1`) | $f_{\text{NOR2}} / f_{\text{NAND2}}$ | Divided `uio[5]` (`INV ÷ 65536`) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **TT** (`25 °C, 3.30 V`) | **129.28 MHz** | **83.83 MHz** | **68.72 MHz** | **0.820** | **1,973 Hz** |
| **FF** (`-40 °C, 3.60 V`) | **216.82 MHz** | **143.20 MHz** | **120.90 MHz** | **0.844** | **3,308 Hz** |
| **SS** (`125 °C, 3.00 V`) | **66.82 MHz** | **42.54 MHz** | **34.24 MHz** | **0.805** | **1,020 Hz** |

## External hardware

No external hardware is required beyond the standard Tiny Tapeout demo board (RP2040/RP2350).