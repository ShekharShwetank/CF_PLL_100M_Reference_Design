# Verification

## Plan

`python3 -m unittest discover -s pll/tests -v`

Checks the legal `p`/`q` window, the 100 MHz pair from 40 MHz, the four-bit `q` limit, and that a non-integer half-period is flagged as truncated by the behavioral model.

## Block

`make block-sim` regenerates the p/q table and the simulation model, then runs cocotb against `pll_ctrl` and `verilog/rtl/CF_PLL_100M_sim.v` under Icarus. No Caravel and no firmware.

The 17 tests cover reset values, the p/q interlock, lock and `LOCK_TIME` from the Wishbone clock and from `user_clock2`, a chattering lock that must not pass the filter, timeout with the reference stopped and with `q = 0`, all four meter channels, GPIO references at 10 MHz and 12.5 MHz, three window lengths, the min/max compare, continuous mode, a dead channel while the PLL is held, the `CLK_OUT` divider, the monitor mux, the IRQ mask and write-1-to-clear, and `READY_FREQ_EN`.

Activate the virtualenv first so `cocotb-config` is on `PATH`:

```bash
source /home/shekhar/Desktop/work/.work_env/bin/activate
```

`make -C verilog/dv/block gl` is the same 17 tests on the hardened `pll_ctrl` netlist. It needs B3.

## Chip

`cf verify --all` runs the eight caravel-cocotb tests. Firmware links `fw/cf_pll_demo.h`.

| Test | What it checks |
|---|---|
| `pll_smoke` | `ID`, reset `CTRL`, reset `DIV` on the UART |
| `pll_lock_wbclk` | `LOCK_TIME`, `READY`, and the GPIO 37 period at divide-by-10 (10 MHz from 100 MHz) |
| `pll_ref_gpio` | Python toggles GPIO 36 at 10 MHz. Firmware runs 100 MHz and 62.5 MHz. |
| `pll_ref_uclk2` | `user_clock2` as the reference. On the default Caravel clocking this is the same clock as Wishbone. |
| `pll_sweep` | The Wishbone row of `fw/pll_points.h` |
| `pll_monitors` | `FM_PCTR` matches `FM_QCTR`, and GPIO 31 toggles when the mux selects `p_ctr_out` |
| `pll_supervisor` | A compare that must fail, then `RESET` after lock, which sets `LOCK_LOST` and drops `READY` |
| `pll_interlock` | A new `p` stays staged until hold |

`cf verify --all --sim gl` is the same eight after `pll_ctrl` is hardened. Run `python3 scripts/make_pll_sim.py` first. It writes `verilog/gl/user_project_wrapper.sim.v` and leaves the signoff netlist, which precheck LVS reads, with `.ref(`. The PLL stimulus is still the behavioral model.

GPIO 36 is an input that the reference mux can select. The tests drive it low through reset so a gate-level X does not enter the mux. A board should pull it or drive it.

## Recorded results

These are the runs behind the tree that passed precheck. The commands above are how to repeat them.

| Gate | Result |
|---|---|
| Block RTL, `make block-sim` | 17/17 |
| Block gate level, `make -C verilog/dv/block gl` | 17/17 on `verilog/gl/pll_ctrl.v` |
| Chip RTL, `cf verify --all` | 8/8 |
| Chip gate level, `cf verify --all --sim gl` | 8/8 in 18 h 42 min, on the wrapper netlist before the analog diodes moved |
| Wrapper harden `26_12_04_15_01` | LVS, antenna, and reported DRC pass. Setup and hold clean. Keepout prints `keepout 0` |
| `cf precheck` on 4 Dec 2026, 13:51 UTC | 14/14 required checks pass. Magic DRC was not requested |

The gate-level chip suite was not rerun after the diode move. That harden changes three `sky130_fd_sc_hd__diode_2` connections, from `io_in[33:35]` to `analog_io[26:28]`. Precheck LVS matches the new netlist to the new GDS, and OEB passes.

Wrapper STA at `max_ss_100C_1v60` still counts 9 max-slew and 3 max-capacitance violations, all inside `u_pll_ctrl`. The flow's closing checker does not treat them as a failure. Thirty-two clock-leaf fanout violations are the same leaf-buffer exception accepted on the ROM reference design. There is no timing arc through `CF_PLL_100M`.

## Lint

`verilator --lint-only -Wall` on `pll_ctrl` and the modules under it, with the mux simulation stub. `SYNCASYNCNET` is waived on `wb_rst_i` because that reset is also the async reset of the `pll_out` domain. See [clocking_and_cdc.md](clocking_and_cdc.md).
