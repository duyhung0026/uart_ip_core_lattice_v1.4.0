# AMBA APB 16550 UART IP Core

[![Language](https://img.shields.io/badge/HDL-Verilog-blue.svg)]()
[![Bus](https://img.shields.io/badge/Bus-AMBA%203%20APB-green.svg)]()
[![Verification](https://img.shields.io/badge/System%20Verification-24%2F24%20PASS-brightgreen.svg)]()
[![Synthesis](https://img.shields.io/badge/Vivado%20Synth-340%20LUTs%20%7C%200%20Latches-informational.svg)]()

A synthesizable, full-duplex **16550-compliant UART IP Core** with an **AMBA 3 APB** slave interface, written in pure Verilog HDL. Designed for seamless integration into FPGA and SoC platforms, the core operates in a single synchronous clock domain and features 16-word TX/RX FIFOs, per-character error tracking, a 3-level prioritized interrupt controller, and hardware Character Timeout detection.

---

## 1. Key Features

* **AMBA 3 APB Slave Interface (`0x00` – `0x3C`):** 32-bit word-aligned register interface supporting 0-wait-state read and write transactions (`apb_pready_o = 1'b1`).
* **Single Clock Domain Architecture:** Fully synchronous design driven by `apb_pclk_i` with asynchronous active-low reset (`apb_presetn_i`), eliminating Clock Domain Crossing (CDC) hazards.
* **16-Word TX & RX FIFOs (FWFT):**
  * **XMIT FIFO (`16 x 8-bit`):** Supports back-to-back burst transmission with zero idle gap between frames.
  * **RCVR FIFO (`16 x 11-bit`):** Stores 8-bit received characters alongside **3 per-character error flags** (`Break Interrupt`, `Framing Error`, `Parity Error`), ensuring `LSR` error flags align precisely with the byte being read from `RBR`.
* **Flexible Serial Frame Configuration:**
  * Programmable 16-bit Baud Rate Divisor (`DLR_LSB`, `DLR_MSB`) with 16x oversampling and mid-bit sampling.
  * Configurable character length (**5, 6, 7, or 8 bits**), stop bits (**1, 1.5, or 2 bits**), parity (**None, Odd, Even, Stick-1, Stick-0**), and **Line Break** generation.
* **Prioritized Interrupt Controller & Character Timeout:**
  * 3-level hardware priority encoder in `IIR`: **Receiver Line Status (`0xC6`) > Received Data Available (`0xC4`) / Character Timeout (`0xCC`) > THRE (`0xC2`)**.
  * Configurable RCVR FIFO trigger levels (**1, 4, 8, or 14 bytes**) via `FCR[7:6]`.
  * Built-in **Character Timeout** timer triggering an interrupt if unread data remains below the trigger threshold for 4 character frame periods.
* **Physical Line Robustness:** 2-FF input synchronizer on `rxd_i` with false-start glitch filtering (< 50% bit duration) and automatic start-bit edge resynchronization.

---

## 2. Repository Structure

```text
apb-uart-16550/
├── README.md                        # Project overview, register summary, verification & synthesis results
├── docs/
│   ├── architecture_spec.md         # Detailed micro-architecture, FSM diagrams & bit-level register spec
│   └── Vplan_APB_UART_16550.xlsx    # Industry-style Verification Plan (vPlan) & coverage summary
├── rtl/
│   ├── apb_uart_top.v               # Top-level IP wrapper (APB + UART core)
│   ├── apb_slave.v                  # 0-wait-state AMBA 3 APB protocol interface
│   ├── uart_reg_file.v              # Register map, priority interrupt controller & timeout timer
│   ├── uart_top.v                   # UART datapath integration (baud_gen + TX + RX)
│   ├── baud_gen.v                   # 16-bit programmable 16x baud tick generator
│   ├── uart_tx.v                    # 16x8 XMIT FIFO + 6-state serial transmitter FSM
│   ├── rx_top.v                     # Receiver subsystem wrapper
│   ├── uart_rx.v                    # 2-FF synchronizer, glitch filter & 16x oversampling RX FSM
│   ├── rx_buf.v                     # 16x11 RCVR FIFO with per-character error tracking
│   └── sync_fifo.v                  # Parameterizable FWFT synchronous FIFO
└── tb/
    ├── apb_uart_top_tb.v            # Top-level system self-checking testbench (24/24 PASS)
    ├── uart_top_tb.v                # Datapath unit-level testbench
    └── rx_top_tb.v                  # Receiver unit-level testbench
```

---

## 3. Register Map Summary

All registers are mapped on 32-bit word boundaries (`apb_paddr_i[5:0]`). Lower 8 bits `[7:0]` are active; upper bits `[31:8]` read as `0` and ignore writes. *(See [`docs/architecture_spec.md`](docs/architecture_spec.md) for complete bit-field definitions).*

| Offset | Register | Access | Reset | Description |
| :--- | :--- | :---: | :---: | :--- |
| `0x00` | `RBR` / `THR` | `RO` / `WO` | `0x00` | Receive Buffer Register (Read) / Transmitter Holding Register (Write) |
| `0x04` | `IER` | `RW` | `0x00` | Interrupt Enable Register (`[2]` RLS, `[1]` THRE, `[0]` RDA/Timeout) |
| `0x08` | `IIR` / `FCR` | `RO` / `WO` | `0xC1` / `0x00` | Interrupt Identification Register (Read) / FIFO Control Register (Write) |
| `0x0C` | `LCR` | `RW` | `0x03` | Line Control Register (Word length, stop bits, parity, break control) |
| `0x14` | `LSR` | `RO` | `0x60` | Line Status Register (`TEMT`, `THRE`, `BI`, `FE`, `PE`, `OE`, `DR`) |
| `0x20` | `DLR_LSB` | `WO` | `0x20` | Baud Rate Divisor Latch LSB (Default = `32`) |
| `0x24` | `DLR_MSB` | `WO` | `0x00` | Baud Rate Divisor Latch MSB |

---

## 4. Verification Results (`apb_uart_top_tb`)

The top-level IP core was verified using a **self-checking Verilog testbench (`apb_uart_top_tb.v`)** covering APB bus compliance, FIFO burst behavior, priority interrupts, error injection, and constrained-random traffic (**24 / 24 PASS, 0 FAIL**). *(Full test steps and pass criteria are documented in [`docs/Vplan_APB_UART_16550.xlsx`](docs/Vplan_APB_UART_16550.xlsx)).*

| Test ID | Verification Category | Description & Stress Condition | Status |
| :--- | :--- | :--- | :---: |
| `TC_APB_01` – `04` | **APB Bus & Registers** | Reset defaults (`LSR=0x60`, `IIR=0xC1`), `RW/RO/WO` access rules, and `DLR` divisor latching | **PASS** |
| `TC_APB_05` | **Full-Duplex Loopback** | End-to-end APB `THR` write $\rightarrow$ serial loopback $\rightarrow$ `RBR` read & `LSR.DR` auto-clear | **PASS** |
| `TC_APB_06` – `07` | **16-Word FIFO & Control** | 16-byte back-to-back burst fill/drain and `FCR[1]`/`FCR[2]` synchronous FIFO flush | **PASS** |
| `TC_APB_08` – `09` | **THRE & RDA Interrupts** | `THRE` assertion (`0xC2`) & auto-clear on `IIR` read; RX FIFO 4-byte trigger level (`0xC4`) | **PASS** |
| `TC_APB_10` | **Character Timeout** | Idle timeout interrupt (`0xCC`) after 4 frame periods below trigger level; cleared on `RBR` read | **PASS** |
| `TC_APB_11` | **3-Level Interrupt Priority** | Higher-priority Receiver Line Status (`0xC6`) preempts active `THRE` (`0xC2`) | **PASS** |
| `TC_APB_12` | **Buffer Overrun Error** | 17th incoming byte triggers sticky `LSR[1] (OE)` while preserving all 16 queued bytes | **PASS** |
| `TC_BUG_01` | **False-Start Glitch Filter** | Rejects short negative noise glitches (< 50% bit period) on `rxd_i` without false framing | **PASS** |
| `TC_BUG_02` | **Baud Rate Drift Tolerance** | Receives 8 back-to-back zero-gap frames with **±3.1% clock mismatch** with zero framing errors | **PASS** |
| `TC_BUG_03` | **Constrained-Random Stress** | **50 randomized frames** varying word length (5–8b), parity modes, stop bits & APB stalls | **PASS** |

> *Note: Sub-modules (`rx_top` and `uart_top`) also passed dedicated unit-level self-checking testbenches prior to top-level APB integration.*

---

## 5. FPGA Synthesis & Resource Utilization

Synthesized out-of-context in **Xilinx Vivado** targeting a Kintex-7 device (`xc7k70tfbv676-1`):

| Resource Type | Used | Available | Utilization |
| :--- | :---: | :---: | :---: |
| **Slice LUTs** | **340** | 41,000 | **0.83%** |
| **Slice Registers (Flip-Flops)** | **477** | 82,000 | **0.58%** |
| **Latches** | **0** | — | **0.00%** |
| **Block RAM (BRAM)** | **0** | 135 | **0.00%** |
| **BUFGCTRL** | **1** | 32 | **3.13%** |

* **Clean RTL Coding Style:** Zero inferred latches (`0 Latches`) and zero combinational loops.
* **Benign Synthesis Warnings:** Standard width-mismatch warnings on unused upper APB data bits (`apb_pwdata_i[31:8]`) and constant-driven outputs (`apb_prdata_o[31:8] = 0`, `apb_pready_o = 1`, `apb_pslverr_o = 0`) are preserved intentionally to maintain strict 32-bit AMBA APB interface compliance.

---

## 6. Quick Simulation Guide (Vivado XSim)

1. Create a new RTL project in Vivado and add all Verilog source files from `rtl/`.
2. Add `tb/apb_uart_top_tb.v` as a Simulation Source and set `apb_uart_top_tb` as the top simulation module.
3. Run Behavioral Simulation (`run all`). Expected console output:
   ```text
   ==================================================
   APB_UART_TOP TEST SUMMARY: PASS = 24 | FAIL = 0
   ==================================================
   ```
