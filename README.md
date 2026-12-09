# DDR3 SDRAM Controller Model

## 1. Project Overview
A clearly scoped **DDR3 SDRAM Controller Model** (`ddr3_controller_model.v`) implementing initialization sequencing (`PRECHARGE` → `AUTO REFRESH` → `MRS`), per-bank open-row tracking (row hit vs. row miss precharge/activate), `tRCD`/`tRP`/`tCAS`/`tRFC` timing scheduling, and periodic auto-refresh.

## 2. Problem Statement
Dynamic RAM requires multi-step initialization, periodic refresh before charge leakage, and bank/row management (`PRECHARGE` before opening a different row, `ACTIVATE` + `tRCD` before `READ`/`WRITE`, and `tCAS` read latency).

## 3. Architecture
- **Initialization FSM:** `S_INIT_WAIT` → `S_INIT_PRE` → `S_INIT_REF` → `S_INIT_MRS` → `S_IDLE` (`init_done=1`).
- **Bank/Row Tracker:** Maintains `bank_open[0:3]` and `open_row[0:3]` to issue fast row-hit accesses or `S_PRE`→`S_ACT` on row misses/closed banks.
- **Refresh Scheduler:** Periodic `ref_cnt` triggers `S_REF_PRE` → `S_REF_WAIT` (`CMD_REF`).

## 4. Block Diagram

```mermaid
flowchart LR
    USR["User Request (req_valid / req_addr)"] --> CTRL["Init, Row-Hit & Refresh FSM"]
    CTRL -->|"ACT / PRE / RD / WR / REF / MRS"| DDR["Behavioral DDR3 SDRAM Model"]
    DDR -->|"ddr_rdata (after tCAS)"| CTRL
```

## 5. RTL Module Descriptions
- `rtl/ddr3_controller_model.v` — Parameterized DDR3 controller model (`BANK_BITS=2`, `ROW_BITS=4`, `COL_BITS=4`, `DATA_WIDTH=32`, `T_INIT=4`, `T_RCD=2`, `T_RP=2`, `T_CAS=2`, `T_REFI=32`, `T_RFC=3`).

## 6. Design Methodology
- Explicit 11-state command scheduler FSM, configurable timing parameters, and Verilator `-Wall` clean RTL.

## 7. Verification Methodology
- Behavioral 4-bank DDR3 SDRAM memory model (`tb/ddr3_tb.sv`) enforcing closed-bank read/write protocol checks, `T_CAS` read pipeline delay, refresh counting, and a 1024-word reference scoreboard.

## 8. Test Scenarios
- Power-on initialization sequence (`init_done`).
- 24 randomized multi-bank, multi-row writes followed by 24 read-back scoreboard checks.
- Periodic auto-refresh verification (`ref_count >= 2`).

## 9. Simulation Instructions

```bash
verilator --lint-only -Wall rtl/ddr3_controller_model.v
iverilog -g2012 -Wall -o sim_ddr3.vvp rtl/ddr3_controller_model.v tb/ddr3_tb.sv && vvp sim_ddr3.vvp
```

## 10. Actual Results
- **Verilator Lint:** 0 warnings/errors.
- **Simulation:** `ALL DDR3 CONTROLLER TESTS PASSED (24 multi-bank R/W + 15 refreshes verified)`.

## Simulation Waveforms

![Behavioral DDR3 Controller Initialization and Transaction Waveform](docs/waveforms/ddr3_init_rw_refresh.png)

*Captured from genuine Icarus Verilog behavioral simulation (`ddr3_tb.vcd`, `85.0–385.0 ns` window):*
- **Initialization Sequence:** `state[3:0]` steps through `0x1` (`S_INIT_PRE`) → `0x2` (`S_INIT_REF`) → `0x3` (`S_INIT_MRS`) → `0x4` (`S_IDLE`) as `init_done` asserts at `165 ns`.
- **Write Transactions:** `req_valid`/`req_ready` accept write requests (`req_we = 1`) at `0x2D4`, `0x7D`, `0x372`, and `0x3C3`, driving `ddr_cmd[2:0]`, `ddr_bank[1:0]`, and `ddr_addr[3:0]`.
- *Note: This waveform represents a behavioral controller model simulation against a behavioral DRAM model, not physical DDR3 PHY or JEDEC silicon validation.*

## 11. Known Limitations
- **Behavioral Protocol Model Only:** Models DDR3 command scheduling and timing intervals against a behavioral SDRAM array; **does not** include a physical DDR3 PHY, ODT, DQS/DQ bit-level deskew, or physical JEDEC silicon compliance.

## 12. Future Improvements
- Add burst-of-8 (`BL8`) DDR3 data framing and `tFAW`/`tRRD` multi-bank activation window counters.

## 13. Tools and Versions
- **Verilator:** `5.032`
- **Icarus Verilog:** `-g2012 -Wall` (Ubuntu CI)

## 14. License
MIT — see [LICENSE](LICENSE).
