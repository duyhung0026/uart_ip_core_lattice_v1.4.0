# AMBA APB UART IP Core (Verilog)

> **Project Status: Completed & Fully Verified.**
> **Still rewriting the full report about this spec and checking functional.**

`This design is provided for educational and reference purposes only. All RTL modules and system-level AMBA APB interfaces have been verified through self-checking behavioral simulations and synthesized in Xilinx Vivado.`

This project implements a full-duplex **UART IP Core** with an **AMBA APB Slave interface** and **16-word TX/RX FIFOs** using Verilog HDL, following the **Lattice UART IP User Guide** (`FPGA-IPUG-02105`, v1.5, IP v1.4.0) as a design reference.

The main objective is to understand and implement modular RTL design concepts, including multi-state FSMs, 16x oversampling, First-Word Fall-Through (FWFT) synchronous FIFOs, per-character error tracking, priority interrupt control, and AMBA APB bus integration.

## Hierarchical Architecture

```
apb_uart_top
├── apb_slave           # 0-wait-state AMBA APB slave bus interface
├── uart_reg_file       # 16550/Lattice register map, FCR, timeout & priority interrupts
└── uart_top            # Complete UART serial datapath (TX + RX + Baud Gen)
    ├── baud_gen        # 16-bit programmable divisor & 16x oversampling tick generator
    ├── uart_tx         # UART transmitter FSM + 16x8-bit XMIT FIFO (sync_fifo)
    └── rx_top          # UART receiver subsystem
        ├── uart_rx     # 2-FF synchronizer, false-start filter & 16x oversampling FSM
        └── rx_buf      # 16x11-bit RCVR FIFO (sync_fifo) & per-character error logic

```

## Modules

| File | Module | Description | 
| ----- | ----- | ----- | 
| `sync_fifo.v` | `sync_fifo` | Parameterized First-Word Fall-Through (FWFT) synchronous FIFO supporting simultaneous read/write and synchronous flush. | 
| `baud_gen.v` | `baud_gen` | Generates a 16x baud rate tick (`baud_tick_o`) from the 16-bit Divisor Latch Register (`{dlr_msb_i, dlr_lsb_i}`). | 
| `uart_tx.v` | `uart_tx` | UART transmitter integrating a `16 x 8-bit` XMIT FIFO and FSM (`IDLE → LOAD → START → DATA → PARITY → STOP`). | 
| `uart_rx.v` | `uart_rx` | UART receiver with 2-FF synchronizer, false-start bit detection (`< 50%` start bit width), and 16x oversampling FSM. | 
| `rx_buf.v` | `rx_buf` | `16 x 11-bit` RCVR FIFO storing `{break_cond, framing_err, parity_err, rx_data[7:0]}` for per-character error tracking. | 
| `rx_top.v` | `rx_top` | Receiver top-level wrapper connecting `uart_rx` and `rx_buf`. | 
| `uart_top.v` | `uart_top` | Complete UART datapath integrating `baud_gen`, `uart_tx`, and `rx_top`. | 
| `apb_slave.v` | `apb_slave` | 0-wait-state AMBA APB slave interface converting APB Setup/Access phases into internal register read/write strobes. | 
| `uart_reg_file.v` | `uart_reg_file` | Implements the 32-bit word-aligned register map (`RBR/THR`, `IER`, `IIR/FCR`, `LCR`, `LSR`, `DLR`), 4-character timeout counter, and 3-level priority interrupt controller. | 
| `apb_uart_top.v` | `apb_uart_top` | Top-level AMBA APB UART IP Core connecting `apb_slave`, `uart_reg_file`, and `uart_top`. | 
| `rx_top_tb.v` | `rx_top_tb` | Self-checking testbench for `rx_top` (`16 x 11-bit` RCVR FIFO, error injection, overrun, and simultaneous R/W). | 
| `uart_top_tb.v` | `uart_top_tb` | Self-checking testbench for `uart_top` (loopback, 16-byte TX/RX burst streaming, dynamic baud, full-duplex, break, and overrun). | 
| `apb_uart_top_tb.v` | `apb_uart_top_tb` | System-level self-checking testbench for `apb_uart_top` (APB bus transactions, register permissions, FCR triggers, Character Timeout, and priority interrupts). | 

## Core Features

### 1. UART TX & 16-Word XMIT FIFO (`uart_tx`)

* Configurable character length: **5, 6, 7, or 8 bits** (`char_len_sel_i`).

* Parity support: **None, Even, Odd, and Stick Parity** (`parity_en_i`, `even_parity_sel_i`, `stick_parity_en_i`).

* Configurable stop bits: **1, 1.5, or 2 bits** (`stop_bit_ctrl_i`):

  * `0`: 1 stop bit.

  * `1`: 1.5 stop bits for 5-bit characters; otherwise, 2 stop bits.

* **16-Word XMIT FIFO:** Allows up to 16 bytes to be queued and transmitted back-to-back without idle gaps.

* Break control (`break_ctrl_en_i`), which forces `txd_o` low (`0`).

* Status signals: `thr_empty_o` (XMIT FIFO empty), `xmitr_empty_o` (both XMIT FIFO and TSR empty), and `tx_ready_n_o` (active-low when XMIT FIFO is not full).

### 2. UART RX & 16-Word RCVR FIFO (`rx_top`)

* **16x Oversampling & False-Start Filtering:** Synchronizes `rxd_i` via a 2-FF stage and verifies that the start bit remains low at the midpoint (`8 ticks`) before sampling data bits.

* **16-Word x 11-Bit RCVR FIFO:** Tracks `parity_err_o`, `framing_err_o`, and `break_cond_o` per character; error flags assert only when the corresponding corrupted character reaches the FIFO output head.

* **Overrun Protection:** Asserts `overrun_err_o` only when all 16 RCVR FIFO entries are full and a 17th character completes reception without a simultaneous `RBR` read.

### 3. Baud Rate Generator (`baud_gen`)

The `baud_gen` module uses the 16-bit divisor:

```
divisor = {dlr_msb_i, dlr_lsb_i}

```

It generates a 16x baud rate tick (`baud_tick_o`) with a period of:

```
divisor / 16 clock cycles

```

Example:

* System clock frequency: `100 MHz`

* Target baud rate: `9600 bps`

* Divisor: `10417` (`0x28B1`)

* Tick period: `6510 ns` (16 ticks per bit)

### 4. Register Map & Interrupts (`uart_reg_file`)

| Offset | Register | Access | Reset | Description | 
| ----- | ----- | ----- | ----- | ----- | 
| `0x00` | `RBR` / `THR` | RO / WO | `0x00` | Receive Buffer Register (RCVR FIFO pop) / Transmitter Holding Register (XMIT FIFO push) | 
| `0x04` | `IER` | RW | `0x00` | Interrupt Enable Register (`[2]` RLS, `[1]` THRE, `[0]` RDA/Timeout) | 
| `0x08` | `IIR` / `FCR` | RO / WO | `0xC1` / `0x00` | Interrupt Identification (`[7:6]=2'b11` FIFOs enabled) / FIFO Control (`[7:6]` RX trigger level, `[2:1]` TX/RX FIFO flush) | 
| `0x0C` | `LCR` | RW | `0x03` | Line Control Register (`[6]` Break, `[5]` Stick, `[4]` Even, `[3]` Parity En, `[2]` Stop, `[1:0]` Word Len) | 
| `0x14` | `LSR` | RO | `0x60` | Line Status Register (`[6]` XMITR Emp, `[5]` THR Emp, `[4]` Break, `[3]` FE, `[2]` PE, `[1]` OE, `[0]` DR) | 
| `0x20` | `DLR_LSB` | WO | `0x20` | Divisor Latch Register LSB | 
| `0x24` | `DLR_MSB` | WO | `0x00` | Divisor Latch Register MSB | 

## Design Conventions

Based on the Lattice specification:

* `_i`: Input signal.

* `_o`: Output signal.

* `_n`: Active-low signal.

* Reset: Asynchronous, active-low (`rst_n_i` / `apb_presetn_i`).

## Simulation & Verification

### Vivado (XSim)

1. Add all RTL files (`sync_fifo.v`, `baud_gen.v`, `uart_tx.v`, `uart_rx.v`, `rx_buf.v`, `rx_top.v`, `uart_top.v`, `apb_slave.v`, `uart_reg_file.v`, `apb_uart_top.v`) and testbenches (`rx_top_tb.v`, `uart_top_tb.v`, `apb_uart_top_tb.v`) to the Vivado project.

2. Set `apb_uart_top` as the design top module and `apb_uart_top_tb` as the simulation top module.

3. Run `run all`.

4. Inspect the Tcl Console summary and waveform signals (`apb_paddr_i`, `apb_pwdata_i`, `apb_prdata_o`, `int_o`, `txd_o`, and `rxd_i`).

### Final Verification Summary

| Testbench | Target Module | Test Cases Covered | Result | 
| ----- | ----- | ----- | ----- | 
| `rx_top_tb` | `rx_top` (with 16x11 RCVR FIFO) | 5/8-bit data, Even/Odd/Stick parity errors, false-start glitch, framing/break errors, 16-byte FIFO fill/drain, per-character error tracking, 17th-byte overrun, simultaneous full R/W, FIFO flush, mid-frame reset | **25 / 25 PASS** | 
| `uart_top_tb` | `uart_top` (with 16-word TX & RX FIFOs) | 5/6/7/8-bit loopback, Even/Odd/Stick parity + 2 stop bits, 16-byte TX/RX burst streaming, independent TX/RX FIFO flush, dynamic baud rate reconfiguration, full-duplex simultaneous TX/RX, break generation/detection, 16-byte external overrun | **21 / 21 PASS** | 
| `apb_uart_top_tb` | `apb_uart_top` (Full APB IP Core) | APB register reset & access permissions (`RO`/`WO`/`RW`/`RSVD`), APB loopback & 16-byte burst streaming, `FCR` FIFO flush & RX trigger levels, THRE / RDA / Character Timeout / RLS priority interrupts, 16-byte overrun over APB | **21 / 21 PASS** | 

### AI-Assisted Verification Workflow

During the verification phase, **AI assistance** was utilized to accelerate testplan structuring and self-checking testbench development:

* **Directed & Corner-Case Testplan Generation:** Derived structured verification matrices covering protocol edge cases (false-start glitches, simultaneous full-FIFO read/write boundary conditions, per-character error propagation, and multi-level interrupt preemption).

* **Self-Checking Testbench Automation:** Assisted in building reusable Bus Functional Models (BFMs) for AMBA APB 2-phase (`Setup`/`Access`) transactions, UART serial frame injectors with configurable error injection, and automated `PASS/FAIL` scoreboards.

* **Waveform & Timing Debugging:** Helped isolate and resolve simulation race conditions and synchronization edge cases across hierarchical module boundaries while preserving manual RTL design ownership.

## Synthesis Utilization (Xilinx Vivado 2023.2)

Synthesized standalone on target device **Kintex-7 (`xc7k70tfbv676-1`)** with `apb_uart_top` as the top-level module:

| Resource | Used | Available | Utilization (%) | Notes | 
| ----- | ----- | ----- | ----- | ----- | 
| **Slice LUTs** | 340 | 41,000 | 0.83% | Pure logic LUTs (`LUT as Memory = 0`) | 
| **Slice Registers (Flip-Flops)** | 477 | 82,000 | 0.58% | Includes `16x8` TX FIFO & `16x11` RX FIFO registers (`0` Latches) | 
| **F7 / F8 Muxes** | 24 / 12 | 20,500 / 10,250 | 0.12% | Register readback & FIFO multiplexers | 
| **Block RAM Tile** | 0 | 135 | 0.00% | Distributed flip-flop storage used for 16-word FIFOs | 
| **DSP Slices** | 0 | 240 | 0.00% | — | 
| **BUFGCTRL** | 1 | 32 | 3.13% | Single system clock domain (`apb_pclk_i`) | 

## Reference

* Lattice Semiconductor, *UART IP User Guide*, `FPGA-IPUG-02105`, v1.5 (IP v1.4.0)
