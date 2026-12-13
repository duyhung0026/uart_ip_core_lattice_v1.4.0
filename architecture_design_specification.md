# AMBA APB UART IP Core — Architecture & Design Specification

**Document ID:** `SPEC-UART-APB-16550`  
**Version:** `1.0`  
**Reference Standard:** Lattice Semiconductor UART IP User Guide (`FPGA-IPUG-02105`, v1.5) & AMBA 3 APB Protocol v1.0  

---

## 1. Overview & Top-Level Block Diagram

The **AMBA APB UART IP Core** (`apb_uart_top`) is a synthesizable, full-duplex universal asynchronous receiver/transmitter designed in Verilog HDL. It operates in a single synchronous clock domain (`apb_pclk_i`) with an asynchronous active-low reset (`apb_presetn_i`) and integrates 16-word deep transmit and receive FIFOs along with a 3-level prioritized interrupt controller.

### 1.1. Hierarchical Architecture

```text
+---------------------------------------------------------------------------------------------------+
|                                           apb_uart_top                                            |
|                                                                                                   |
|  +---------------+      +-----------------------+      +---------------------------------------+  |
|  |   apb_slave   |      |     uart_reg_file     |      |               uart_top                |  |
|  |               |      |                       |      |                                       |  |
|  | apb_psel_i    |----->| reg_wr_i / reg_rd_i   |      |  +---------------------------------+  |  |
|  | apb_penable_i |      | reg_addr_i [5:0]      |----->|  |            baud_gen             |  |  |
|  | apb_pwrite_i  |      | reg_wdata_i [31:0]    |      |  |  16-bit Divisor -> 16x Baud Tick|  |  |
|  | apb_paddr_i   |<-----| reg_rdata_o [31:0]    |      |  +----------------+----------------+  |  |
|  | apb_pwdata_i  |      |                       |      |                   | baud_tick_o       |  |
|  | apb_pready_o  |      | - Register Map        |      |         +---------+---------+         |  |
|  | apb_pslverr_o |      | - FCR Trigger Decoder |      |         v                     v         |  |
|  | apb_prdata_o  |      | - Char Timeout Cnt    |      |  +-------------+     +-------------+  |  |
|  +---------------+      | - Priority Int Ctrl   |----->|  |   uart_tx   |     |   rx_top    |  |  |
|                         |                       |      |  |             |     |             |  |  |
|       int_o <-----------| int_o                 |<-----|  | [16x8 FIFO] |     |  [uart_rx]  |  |  |
|                         +-----------------------+      |  |      |      |     |      |      |  |  |
|                                                        |  |      v      |     |      v      |  |  |
|                                                        |  |  [TX FSM]   |     | [16x11 FIFO]|  |  |
|                                                        |  +------+------+     +------+------+  |  |
|                                                        +---------|---------------------|-------+  |
+------------------------------------------------------------------|---------------------|----------+
                                                                   v                     ^
                                                          txd_o, tx_ready_n_o   rxd_i, rx_ready_n_o
```

### 1.2. Top-Level Interface Ports (`apb_uart_top`)

| Port Name | Direction | Width | Reset Value | Description |
| :--- | :---: | :---: | :---: | :--- |
| **Clock & Reset** | | | | |
| `apb_pclk_i` | Input | 1 | — | System and APB bus clock (Single Clock Domain). |
| `apb_presetn_i` | Input | 1 | — | Asynchronous active-low system reset. |
| **AMBA APB Slave Interface** | | | | |
| `apb_psel_i` | Input | 1 | — | Peripheral select signal from APB Master/Bridge. |
| `apb_penable_i` | Input | 1 | — | Indicates the Access phase (2nd cycle) of an APB transfer. |
| `apb_pwrite_i` | Input | 1 | — | Transfer direction (`1`: Write, `0`: Read). |
| `apb_paddr_i` | Input | 6 | — | 6-bit word-aligned register address offset (`0x00` – `0x3C`). |
| `apb_pwdata_i` | Input | 32 | — | 32-bit write data bus (lower 8 bits `[7:0]` utilized). |
| `apb_pready_o` | Output | 1 | `1'b1` | Transfer completion ready signal (hardwired `1'b1` for 0-wait-state). |
| `apb_pslverr_o` | Output | 1 | `1'b0` | Transfer error response (hardwired `1'b0`). |
| `apb_prdata_o` | Output | 32 | `32'h0` | 32-bit zero-extended read data bus. |
| **Interrupt & Serial Interface** | | | | |
| `int_o` | Output | 1 | `1'b0` | Active-high common interrupt request line to processor/PLIC. |
| `rxd_i` | Input | 1 | — | Asynchronous serial data input (`1'b1` = Marking/Idle). |
| `txd_o` | Output | 1 | `1'b1` | Serial data output (`1'b1` = Marking/Idle). |
| `rx_ready_n_o` | Output | 1 | `1'b1` | Active-low flag indicating RCVR FIFO is non-empty (`~data_rdy`). |
| `tx_ready_n_o` | Output | 1 | `1'b0` | Active-low flag indicating XMIT FIFO is not full (`~tx_fifo_full`). |

---

## 2. AMBA APB Bus Protocol (`apb_slave`)

The `apb_slave` module implements a **0-wait-state AMBA 3 APB completer**. Because `apb_pready_o` is permanently asserted (`1'b1`), every valid APB transaction completes in exactly **two clock cycles**:

1. **Setup Phase (`apb_psel_i = 1`, `apb_penable_i = 0`):** Address `apb_paddr_i` and direction `apb_pwrite_i` are presented by the Master. Internal strobes `reg_wr_o` and `reg_rd_o` remain `0`.
2. **Access Phase (`apb_psel_i = 1`, `apb_penable_i = 1`):**
   * **Write Transaction (`apb_pwrite_i = 1`):** `reg_wr_o` asserts for 1 clock cycle, latching `reg_wdata_o` into the addressed register or pushing a byte into the XMIT FIFO on the rising edge of `apb_pclk_i`.
   * **Read Transaction (`apb_pwrite_i = 0`):** `reg_rd_o` asserts for 1 clock cycle, driving combinational read multiplexer output `reg_rdata_i` onto `apb_prdata_o` and triggering side-effects (e.g., popping RCVR FIFO on `RBR` read or clearing `THRE` on `IIR` read).

---

## 3. Register Map & Bit-Field Definitions (`uart_reg_file`)

All registers are mapped on 32-bit word-aligned boundaries (`ADDR_W = 6`). Unused upper bits `[31:8]` always read as `0` and ignore writes.

### 3.1. Address Map Summary

| Offset | Register | Access | Reset | Description |
| :---: | :---: | :---: | :---: | :--- |
| `0x00` | `RBR` | `RO` | `0x00` | Receive Buffer Register (pops RCVR FIFO on read) |
| `0x00` | `THR` | `WO` | `0x00` | Transmitter Holding Register (pushes XMIT FIFO on write) |
| `0x04` | `IER` | `RW` | `0x00` | Interrupt Enable Register |
| `0x08` | `IIR` | `RO` | `0xC1` | Interrupt Identification Register |
| `0x08` | `FCR` | `WO` | `0x00` | FIFO Control Register |
| `0x0C` | `LCR` | `RW` | `0x03` | Line Control Register |
| `0x10` | `RSVD` | `RSVD` | `0x00` | Reserved (Reads `0`, writes ignored) |
| `0x14` | `LSR` | `RO` | `0x60` | Line Status Register |
| `0x18–0x1C` | `RSVD` | `RSVD` | `0x00` | Reserved (Reads `0`, writes ignored) |
| `0x20` | `DLR_LSB` | `WO` | `0x20` | Divisor Latch Register LSB (Default = `32`) |
| `0x24` | `DLR_MSB` | `WO` | `0x00` | Divisor Latch Register MSB |
| `0x28–0x3C` | `RSVD` | `RSVD` | `0x00` | Reserved (Reads `0`, writes ignored) |

---

### 3.2. Bit-Level Register Descriptions

#### A. Interrupt Enable Register (`IER` — Offset `0x04`, `RW`, Reset: `0x00`)

| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:3]` | `reserved` | `RSVD` | `0` | Unused; reads as `0`. |
| `[2]` | `rls_int_en` | `RW` | `1'b0` | **Receiver Line Status Interrupt Enable:** `1` enables interrupt on `OE`, `PE`, `FE`, or `BI` in `LSR`. |
| `[1]` | `thre_int_en` | `RW` | `1'b0` | **Transmitter Holding Register Empty Interrupt Enable:** `1` enables interrupt when XMIT FIFO becomes empty. |
| `[0]` | `rda_int_en` | `RW` | `1'b0` | **Received Data Available & Timeout Interrupt Enable:** `1` enables interrupt when RCVR FIFO reaches trigger level or on Character Timeout. |

---

#### B. Interrupt Identification Register (`IIR` — Offset `0x08`, `RO`, Reset: `0xC1`)

| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:8]` | `reserved` | `RSVD` | `0` | Unused; reads as `0`. |
| `[7:6]` | `fifos_en` | `RO` | `2'b11` | **FIFOs Enabled Indicator:** Hardwired to `2'b11` indicating 16-word XMIT and RCVR FIFOs are active. |
| `[5:4]` | `reserved` | `RSVD` | `2'b00` | Reads as `0`. |
| `[3:1]` | `int_id` | `RO` | `3'b000` | **Interrupt Source ID:** Encodes highest-priority pending interrupt (see Section 5). |
| `[0]` | `int_pending_n` | `RO` | `1'b1` | **Active-Low Interrupt Pending:** `0` = Interrupt pending (`int_o = 1`); `1` = No interrupt pending (`int_o = 0`). |

---

#### C. FIFO Control Register (`FCR` — Offset `0x08`, `WO`, Reset: `0x00`)

| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:8]` | `reserved` | `RSVD` | `0` | Ignored on write. |
| `[7:6]` | `trig_lvl` | `WO` | `2'b00` | **RCVR FIFO Trigger Level:** Sets byte count threshold for RDA interrupt (`00`: 1 byte, `01`: 4 bytes, `10`: 8 bytes, `11`: 14 bytes). |
| `[5:3]` | `reserved` | `RSVD` | `0` | Ignored on write. |
| `[2]` | `tx_fifo_rst` | `WO` | `1'b0` | **XMIT FIFO Reset (Self-Clearing):** Writing `1` generates a 1-cycle synchronous flush (`tx_fifo_clr_o`) clearing all entries in XMIT FIFO. |
| `[1]` | `rx_fifo_rst` | `WO` | `1'b0` | **RCVR FIFO Reset (Self-Clearing):** Writing `1` generates a 1-cycle synchronous flush (`rx_fifo_clr_o`) clearing all entries in RCVR FIFO. |
| `[0]` | `reserved` | `RSVD` | `0` | Ignored (FIFO mode is permanently enabled). |

---

#### D. Line Control Register (`LCR` — Offset `0x0C`, `RW`, Reset: `0x03`)

| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:7]` | `reserved` | `RSVD` | `0` | Unused; reads as `0`. |
| `[6]` | `break_ctrl_en` | `RW` | `1'b0` | **Break Control:** `1` forces serial output `txd_o` continuously low (`0` — Spacing state). |
| `[5]` | `stick_parity_en` | `RW` | `1'b0` | **Stick Parity Enable:** When `parity_en = 1`, forces parity bit to fixed `~even_parity_sel` (`1` for Odd, `0` for Even). |
| `[4]` | `even_parity_sel` | `RW` | `1'b0` | **Even Parity Select:** `1` = Even parity; `0` = Odd parity. |
| `[3]` | `parity_en` | `RW` | `1'b0` | **Parity Enable:** `1` = Appends/checks parity bit; `0` = No parity bit. |
| `[2]` | `stop_bit_ctrl` | `RW` | `1'b0` | **Stop Bit Control:** `0` = 1 stop bit; `1` = 1.5 stop bits (when `char_len_sel = 2'b00`) or 2 stop bits (otherwise). |
| `[1:0]` | `char_len_sel` | `RW` | `2'b11` | **Character Word Length:** `00` = 5 bits, `01` = 6 bits, `10` = 7 bits, `11` = 8 bits (Default: 8-bit). |

---

#### E. Line Status Register (`LSR` — Offset `0x14`, `RO`, Reset: `0x60`)

| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:7]` | `reserved` | `RSVD` | `0` | Unused; reads as `0`. |
| `[6]` | `xmitr_empty` | `RO` | `1'b1` | **Transmitter Empty:** `1` when both XMIT FIFO and Transmitter Shift Register (TSR) are completely empty. |
| `[5]` | `thr_empty` | `RO` | `1'b1` | **THR / XMIT FIFO Empty:** `1` when XMIT FIFO contains 0 bytes. |
| `[4]` | `break_cond` | `RO` | `1'b0` | **Break Interrupt Indicator:** `1` when character at RCVR FIFO head was received during a line break (`rxd_i = 0` for full frame). Cleared on `LSR` read. |
| `[3]` | `framing_err` | `RO` | `1'b0` | **Framing Error Indicator:** `1` when character at RCVR FIFO head lacked a valid stop bit (`0` sampled at stop midpoint). Cleared on `LSR` read. |
| `[2]` | `parity_err` | `RO` | `1'b0` | **Parity Error Indicator:** `1` when character at RCVR FIFO head failed parity verification. Cleared on `LSR` read. |
| `[1]` | `overrun_err` | `RO` | `1'b0` | **Overrun Error Indicator:** `1` when a new character finished shifting while RCVR FIFO (16 entries) was full. Cleared on `LSR` read. |
| `[0]` | `data_rdy` | `RO` | `1'b0` | **Data Ready:** `1` when RCVR FIFO holds at least 1 unread character. |

---

## 4. Datapath Subsystems & Finite State Machines (FSMs)

### 4.1. Baud Rate Generator (`baud_gen`)

The baud generator divides `apb_pclk_i` using the 16-bit divisor `{dlr_msb_o, dlr_lsb_o}` to output a single-cycle `baud_tick_o` strobe at **16x the target baud rate**:

$$\text{Divisor} = \frac{f_{\text{apb\_pclk}}}{16 \times \text{Baud Rate}} \times 16 = \frac{f_{\text{apb\_pclk}}}{\text{Baud Rate}}$$

* Every 16 `baud_tick_o` pulses equal **1 bit period** (`16 ticks/bit`).
* Writing to either `DLR_LSB` (`0x20`) or `DLR_MSB` (`0x24`) immediately reloads the internal counter to prevent phase drift during dynamic baud rate reconfiguration.

---

### 4.2. Transmitter Subsystem (`uart_tx`)

`uart_tx` pairs a **16-word x 8-bit FWFT `sync_fifo`** (XMIT FIFO) with a 6-state serializing FSM:

```text
  [IDLE] --(!fifo_empty)--> [LOAD] --(1 clk)--> [START] --(16 ticks)--> [DATA (5..8 bits)]
    ^                                                                        |
    |                                                         +--------------+--------------+
    +-----(16/24/32 ticks)----- [STOP] <--(16 ticks)-- [PARITY] <--(par_en)---+--(!par_en)---+
```

* **`IDLE`:** Holds `txd_o = 1'b1` (unless `break_ctrl_en_i = 1`). Monitors `!tx_fifo_empty`.
* **`LOAD`:** Pops the head byte from XMIT FIFO into the Transmitter Shift Register (TSR) and computes parity.
* **`START`:** Drives `txd_o = 1'b0` for 16 `baud_tick_o` pulses.
* **`DATA`:** Shifts out `char_len_sel` bits LSB-first (`D0` $\rightarrow$ `Dn`), holding each bit for 16 ticks.
* **`PARITY` (Optional):** Drives computed Even, Odd, or Stick parity bit for 16 ticks.
* **`STOP`:** Drives `txd_o = 1'b1` for 16 ticks (1 stop bit), 24 ticks (1.5 stop bits for 5-bit characters), or 32 ticks (2 stop bits). Returns immediately to `LOAD` if XMIT FIFO is non-empty for zero-gap back-to-back transmission.

---

### 4.3. Receiver Subsystem (`uart_rx` & `rx_buf`)

#### A. 2-FF Synchronizer & False-Start Filtering (`uart_rx`)
1. Incoming `rxd_i` passes through a **2-Flip-Flop synchronizer** (`rxd_sync`) to eliminate metastability.
2. Upon detecting a falling edge (`1 -> 0`) in `IDLE`, the FSM transitions to `START` and counts 8 `baud_tick_o` pulses (50% bit midpoint).
3. If `rxd_sync` returns to `1` before tick 8, the pulse is rejected as a **false-start noise glitch** and the FSM aborts back to `IDLE`.

#### B. Receiver FSM State Diagram (`uart_rx`)

```text
  [IDLE] --(falling edge)--> [START] --(8 ticks & rxd==0)--> [DATA (5..8 bits)]
    ^                           |                                    |
    +---(rxd==1 before 8t)------+                     +--------------+--------------+
    |                                                 v                             |
    +---(push 11-bit word)-- [STOP] <--(16 ticks)-- [PARITY] <--(par_en)------------+
```

* **`DATA`:** Samples `rxd_sync` at the exact center (every 16 ticks after start midpoint) of each data bit.
* **`PARITY` (Optional):** Samples parity bit at midpoint and compares against expected parity; sets `parity_err` on mismatch.
* **`STOP`:** Samples stop bit at midpoint:
  * If `rxd_sync == 1'b0`, asserts `framing_err = 1'b1`.
  * Furthermore, if all data bits, parity bit, and stop bit were `0`, asserts `break_cond = 1'b1`.

#### C. Per-Character Error Tracking (`rx_buf` — 16x11-bit RCVR FIFO)
Each received character is pushed into a **16-word x 11-bit FWFT `sync_fifo`** formatted as:

```text
  Bit [10]      Bit [9]        Bit [8]       Bits [7:0]
+------------+--------------+-------------+--------------+
| break_cond | framing_err  | parity_err  | rx_data[7:0] |
+------------+--------------+-------------+--------------+
```

* Because `sync_fifo` operates in **First-Word Fall-Through (FWFT)** mode, `LSR` error flags (`break_cond`, `framing_err`, `parity_err`) reflect the status of the **exact character currently at the FIFO output head** (`rbr_data_o`), ensuring software accurately identifies which byte in a burst suffered corruption.
* Error flags latch cleanly on `LSR` assertion and clear when the host reads `LSR` (`lsr_rd_i = 1`).
* If RCVR FIFO is full (`rx_fifo_cnt == 16`) when `uart_rx` completes a new frame without a simultaneous `rbr_rd_i`, the incoming word is dropped and sticky flag `overrun_err` is set until `LSR` is read.

---

## 5. Priority Interrupt Controller & Character Timeout

### 5.1. Three-Level Priority Encoding (`IIR`)

`uart_reg_file` evaluates active interrupt sources (masked by `IER`) using strict priority arbitration:

| Priority | `IIR[3:0]` | `IIR` (FIFO Mode) | Interrupt Type | Trigger Condition | Clearing Mechanism |
| :---: | :---: | :---: | :--- | :--- | :--- |
| **1 (Highest)** | `4'b0110` | `0xC6` | **Receiver Line Status (RLS)** | `IER[2] & (OE \| PE \| FE \| BI)` | Reading `LSR` (`0x14`) |
| **2a** | `4'b0100` | `0xC4` | **Received Data Available (RDA)** | `IER[0] & (rx_fifo_cnt >= trig_threshold)` | Reading `RBR` (`0x00`) until `rx_fifo_cnt < trig_threshold` |
| **2b** | `4'b1100` | `0xCC` | **Character Timeout** | `IER[0] & (0 < rx_fifo_cnt < trig_threshold)` & idle for $\ge 4$ character frames | Reading `RBR` (`0x00`) or flushing RCVR FIFO |
| **3 (Lowest)** | `4'b0010` | `0xC2` | **THR Empty (THRE)** | `IER[1] & thr_empty` | Writing to `THR` (`0x00`) **OR** reading `IIR` (`0x08`) while THRE is active |
| **—** | `4'b0001` | `0xC1` | **None** | No enabled interrupt pending | — |

### 5.2. Character Timeout Counter Mechanism

To prevent small packets (fewer bytes than `FCR.trig_lvl`) from remaining stranded indefinitely in the RCVR FIFO:

1. A 22-bit idle timer (`timeout_cnt`) increments on every `apb_pclk_i` cycle whenever `rx_fifo_cnt > 0`.
2. Any RCVR FIFO activity (`rx_fifo_cnt` change, `RBR` read `rbr_rd_o`, or `rx_fifo_clr_o`) immediately resets `timeout_cnt` and `timeout_pending` to `0`.
3. If no activity occurs for **4 standard character times** ($\approx 40 \times \text{Divisor}$ clock cycles), `timeout_pending` asserts, raising `int_o` with `IIR = 0xCC` until the host drains `RBR`.