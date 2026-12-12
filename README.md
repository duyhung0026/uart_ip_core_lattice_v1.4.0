# AMBA APB UART IP Core (Verilog)

> **Project Status: Datapath & 16-Word FIFOs Verified (21/21 PASS).**

> **Full APB top-level (`apb_uart_top`) integration & final bus verification in progress.**

`This design is provided for educational and reference purposes only. It may contain design errors, functional limitations, or deviations from the intended specifications, and top-level APB verification is still ongoing.`

This project implements a full-duplex **UART IP Core** with an **AMBA APB Slave interface** and **16-word TX/RX FIFOs** using Verilog HDL, following the **Lattice UART IP User Guide** (`FPGA-IPUG-02105`, v1.5, IP v1.4.0) as a design reference.

The main objective is to understand and implement modular RTL design concepts, including multi-state FSMs, 16x oversampling, First-Word Fall-Through (FWFT) synchronous FIFOs, per-character error tracking, priority interrupt control, and AMBA APB bus integration.

---

## Hierarchical Architecture

```text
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

---

## Modules

| File | Module | Description |
| :--- | :--- | :--- |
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

---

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

```text
divisor = {dlr_msb_i, dlr_lsb_i}
```

It generates a 16x baud rate tick (`baud_tick_o`) with a period of:

```text
divisor / 16 clock cycles
```

Example:
* System clock frequency: `100 MHz`
* Target baud rate: `9600 bps`
* Divisor: `10417` (`0x28B1`)
* Tick period: `6510 ns` (16 ticks per bit)

### 4. Register Map & Interrupts (`uart_reg_file`)

| Offset | Register | Access | Reset | Description |
| :--- | :--- | :---: | :---: | :--- |
| `0x00` | `RBR` / `THR` | RO / WO | `0x00` | Receive Buffer Register (RCVR FIFO pop) / Transmitter Holding Register (XMIT FIFO push) |
| `0x04` | `IER` | RW | `0x00` | Interrupt Enable Register (`[2]` RLS, `[1]` THRE, `[0]` RDA/Timeout) |
| `0x08` | `IIR` / `FCR` | RO / WO | `0xC1` / `0x00` | Interrupt Identification (`[7:6]=2'b11` FIFOs enabled) / FIFO Control (`[7:6]` RX trigger level, `[2:1]` TX/RX FIFO flush) |
| `0x0C` | `LCR` | RW | `0x03` | Line Control Register (`[6]` Break, `[5]` Stick, `[4]` Even, `[3]` Parity En, `[2]` Stop, `[1:0]` Word Len) |
| `0x14` | `LSR` | RO | `0x60` | Line Status Register (`[6]` XMITR Emp, `[5]` THR Emp, `[4]` Break, `[3]` FE, `[2]` PE, `[1]` OE, `[0]` DR) |
| `0x20` | `DLR_LSB` | WO | `0x20` | Divisor Latch Register LSB |
| `0x24` | `DLR_MSB` | WO | `0x00` | Divisor Latch Register MSB |

---

## Design Conventions

Based on the Lattice specification:
* `_i`: Input signal.
* `_o`: Output signal.
* `_n`: Active-low signal.
* Reset: Asynchronous, active-low (`rst_n_i` / `apb_presetn_i`).

---

## Simulation & Verification

### Vivado (XSim)

1. Add all RTL files (`sync_fifo.v`, `baud_gen.v`, `uart_tx.v`, `uart_rx.v`, `rx_buf.v`, `rx_top.v`, `uart_top.v`) and testbenches (`rx_top_tb.v`, `uart_top_tb.v`) to the Vivado project.
2. Set `uart_top_tb` (or `rx_top_tb`) as the simulation top module.
3. Run `run all`.
4. Inspect the Tcl Console summary and waveform signals (`txd_o`, `rxd_i`, `rbr_data_o`, `rx_fifo_cnt_o`, and LSR error flags).

### Current Verification Summary

| Testbench | Target Module | Test Cases | Result |
| :--- | :--- | :--- | :---: |
| `rx_top_tb` | `rx_top` (with 16x11 RCVR FIFO) | 5/8-bit data, Even/Odd/Stick parity errors, false-start glitch, framing/break errors, 16-byte FIFO fill/drain, per-character error tracking, 17th-byte overrun, simultaneous full R/W, FIFO flush, mid-frame reset | **25 / 25 PASS** |
| `uart_top_tb` | `uart_top` (with 16-word TX & RX FIFOs) | 5/6/7/8-bit loopback, Even/Odd/Stick parity + 2 stop bits, 16-byte TX/RX burst streaming, independent TX/RX FIFO flush, dynamic baud rate reconfiguration, full-duplex simultaneous TX/RX, break generation/detection, 16-byte external overrun | **21 / 21 PASS** |
| `apb_uart_top_tb` | `apb_uart_top` (Full APB IP Core) | APB register R/W, FCR trigger levels, Character Timeout & priority interrupts | *Pending* |

---

## Resolved Issues

* **Parity calculation and character length (`uart_tx`):**
  * *Previous Issue:* `data_mask` depended on `last_bit_idx`, which was registered at the end of `S_LOAD`, causing a 1-cycle mismatch when calculating `parity_bit_reg` during `S_LOAD` after changing `char_len_sel_i`.
  * *Resolution:* Replaced the dependency on registered `last_bit_idx` with a combinational `load_mask` derived directly from `char_len_sel_i` (`(8'h01 << (char_len_sel_i + 4'd5)) - 8'h01`), ensuring accurate parity computation on the very first frame for all character lengths (5, 6, 7, and 8 bits).

---

## Reference
* Lattice Semiconductor, *UART IP User Guide*, `FPGA-IPUG-02105`, v1.5 (IP v1.4.0)
