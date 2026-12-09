# DDR3 SDRAM Controller Model

**Project 10 of the Advanced VLSI Engineering Portfolio 2027**

A clearly scoped **DDR3 SDRAM Controller Model** (`ddr3_controller_model.v`) implementing initialization sequencing (`PRECHARGE` -> `AUTO REFRESH` -> `MRS`), per-bank open-row tracking (row hit vs. row miss precharge/activate), `tRCD`/`tRP`/`tCAS`/`tRFC` timing scheduling, and periodic auto-refresh.

## Scope & Physical Limitations
- **Behavioral Protocol Model:** Models DDR3 command scheduling and timing intervals against a behavioral SDRAM array; **does not** include a physical DDR3 PHY, ODT, DQS/DQ bit-level deskew, or physical JEDEC silicon compliance.

## Running Simulation & Lint

```bash
verilator --lint-only -Wall rtl/ddr3_controller_model.v
iverilog -g2012 -Wall -o sim_ddr3.vvp rtl/ddr3_controller_model.v tb/ddr3_tb.sv && vvp sim_ddr3.vvp
```

## License
MIT — see [LICENSE](LICENSE).
