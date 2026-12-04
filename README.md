# CF_PLL_100M reference design

A Caravel user project whose only catalog IP is `CF_PLL_100M` 0.2.0. The management RISC-V core is the CPU. The management UART is the console. The PLL is the block under study: reference selection, the `p` and `q` dividers, lock, the divider monitors, and a frequency counter.

The public PLL GDS is an abstract. ChipFoundry substitutes the analog leaf at tapeout. This repository shows how to pin it out, how to start it, and how to tell from the counters whether the output is the frequency that was asked for.

`pll_ctrl` and `CF_PLL_100M` are hard macros. The wrapper is synthesized, so the clock tree and the GPIO diodes are ordinary cells.

## What you can do from the Wishbone port

Base address `0x3000_0000`. Nineteen registers. The map is [docs/register_map.md](docs/register_map.md).

`CTRL` resets to `0x00010007`: `PD`, `PD_VDD`, `RESET`, and the READY pin are on. `DIV` resets to `0x00000E23`, which is `p = 35`, `q = 14`, 100 MHz from the 40 MHz Caravel clock. `ANA` resets to `0x00100001`: `icpsel = 1`, `trim_b = 1`. Those analog defaults follow the PSoC 3 part this macro comes from. ChipFoundry has not confirmed them. See [docs/ip_issues.md](docs/ip_issues.md).

`p`, `q`, the reference select, and the analog word are staged. They reach the pins only while the PLL is held (`PD`, `PD_VDD`, or `RESET`). A write while it is running sets `CFG_PENDING` and waits.

## Pins

| `mprj_io` | Name | Direction |
|---|---|---|
| 31 | `MON` | out. `MON_SEL` picks lock, `setb_buf`, `p_ctr_out`, `q_ctr_out`, the reference, `pll_ready`, or the meter gate. |
| 32 | `READY` | out. `pll_ready` when `READY_PIN_EN` is set. |
| 33 | `i_in` | analog, `analog_io[26]`. Bias into the PLL. |
| 34 | `VctrlIO` | analog, `analog_io[27]`. |
| 35 | `vpwr_int` | analog, `analog_io[28]`. The internal analog supply. It is not on the chip PDN. |
| 36 | `REF_IN` | in. Reference select 2. |
| 37 | `CLK_OUT` | out. `pll_out / (2 * (CLKOUT_DIV + 1))`. |

Pins 0–7 stay with Caravel housekeeping. Reference select 0 is `wb_clk_i`. Select 1 is `user_clock2`, which is the same external clock as `wb_clk_i` until firmware enables the Caravel DLL. Select 3 holds the reference low.

`pll_ready` is filtered lock, the PLL not held, no sticky lock-loss, and (if `READY_FREQ_EN` is set) the last frequency compare inside `FM_MIN`/`FM_MAX`. It stays low after a loss until software clears `LOCK_LOST`. That is the signal a later clock switch can use without waiting for firmware.

## Bring-up

[docs/pll_programming.md](docs/pll_programming.md) is the sequence and the worked `p`/`q` examples. The short version, from `fw/cf_pll_demo.h`:

```c
cf_pll_config(PLL_REF_WB, 35, 14, PLL_ANA_RESET);
cf_pll_start(200000);
cf_pll_measure(4000, counts);
```

`make plan` rebuilds `fw/pll_points.h` and the cocotb golden file.

## Tests that are already run

From this directory, after `source /home/shekhar/Desktop/work/.work_env/bin/activate`:

```bash
make block-sim
```

That is the p/q unit tests and 17 block-level cocotb tests. No Caravel. The list is [docs/verification.md](docs/verification.md).

## What you run

These are the long flows. Each one is a gate. B4 needs the netlist from B3.

**B0. Environment, once**

```bash
source /home/shekhar/Desktop/work/.work_env/bin/activate
cf setup --pdk sky130A --only-pdk
cf setup --pdk sky130A --no-caravel-lite --only-caravel --overwrite
cf setup --pdk sky130A --only-mcw --only-cocotb --overwrite
cf setup --pdk sky130A --only-precheck
```

Gate: `caravel/mag/caravel_core.mag` or `caravel_core.mag.gz` exists, and `verilog/dv/cocotb/design_info.yaml` exists with absolute paths. Tag 2026.2.9 ships the core layouts gzipped. `gen_gpio_defaults.py` uncompresses `caravel_core.mag.gz` itself. It does not uncompress `caravan_core.mag.gz`, so run `gunzip -k caravel/mag/caravan_core.mag.gz` once after this setup or the script errors after it has already written `verilog/gl/caravel_core.v`. LibreLane stays on the shuttle pin `cf setup` installs. Do not install a newer LibreLane over it.

**B1.** Already run here: `make block-sim`. Gate: the unit tests and 17 block tests pass.

**B2. Chip RTL**

```bash
cf verify --all
```

Gate: 8/8. The tests are in `verilog/dv/cocotb/all_tests.yaml`.

**B3. Harden `pll_ctrl`**

```bash
cf harden pll_ctrl
```

Gate: setup and hold at or above 0 in all 9 corners, lint and synth checks 0, LVS, DRC, and XOR clean.

**B4. Gate-level block**

```bash
make -C verilog/dv/block gl
```

Gate: the same 17 tests on `verilog/gl/pll_ctrl.v`.

**B5. Harden the wrapper**

```bash
make pll-lef
cf harden user_project_wrapper
klayout -b -r scripts/pll_abstract/check_pll_keepout.py -rd gds=gds/user_project_wrapper.gds
```

`make pll-lef` rewrites the project LEF from the catalog LEF. Do it before the harden if the catalog LEF has changed. Gate: the flow finishes, the power step does not report an unconnected `u_cf_pll_100m` or `u_pll_ctrl`, and the keepout script prints `keepout 0`. The PLL has no liberty, so there is no timing arc through it. `pll_ctrl` is timed on its own in B3.

The macro sits at (80, 420) µm, N orientation, so a met5 strap pair crosses the 384 µm height and `vpwr_int` stays near GPIO 35. If the power step misses a rail, move it by a multiple of the 180 µm strap pitch and harden again.

**B6. Full-chip gate-level**

```bash
python3 scripts/make_pll_sim.py
cf verify pll_smoke --sim gl
cf verify --all --sim gl
```

`make_pll_sim.py` writes `verilog/gl/user_project_wrapper.sim.v`. That copy is the hardened netlist with the one `.ref(` connection rewritten to `.\ref (`, which is what Icarus `-g2012` accepts. The file `verilog/gl/user_project_wrapper.v` stays as the harden wrote it. Precheck LVS reads that file, and the escaped form makes it drop the reference pin. Run the script again after every wrapper harden. Gate-level simulation also needs the full Caravel tree from B0. Caravel-lite has no `caravel_core` layout, and `gen_gpio_defaults` then never writes `verilog/gl/caravel_core.v`.

Gate: 8/8. The first command is the cheap one. It must compile before the full run is worth starting.

**B7. Precheck**

```bash
cf precheck
```

Gate: the required checks pass. LVS reads `lvs/user_project_wrapper/lvs_config.json`, which uses a wrap that does not tie `nwl` and `sub`. The extracted core has no such pins. Run this after the wrapper harden that places the analog diodes. The other analog-leaf risks are in [docs/ip_issues.md](docs/ip_issues.md). Magic DRC is not part of this command. Add `--magic-drc` to include it.

## What this tree already passed

The wrapper harden is `openlane/user_project_wrapper/runs/26_12_04_15_01`. Precheck is `precheck_results/04_DEC_2026___13_01_51`, and `.cf/project.json` records `passed: true`.

- Block RTL and the hardened `pll_ctrl` netlist: 17/17.
- Chip RTL: 8/8.
- Chip gate level: 8/8 in 18 h 42 min. That run used the wrapper netlist from before the analog diodes moved onto `analog_io`. The later harden only moves those three diodes. Its GDS matches that netlist in LVS. The eight tests were not repeated.
- Wrapper: LVS, antenna, and the reported DRC pass. Setup and hold are clean. `check_pll_keepout.py` on `gds/user_project_wrapper.gds` prints `keepout 0`.
- `cf precheck`: the 14 required checks pass, including FEOL, BEOL, LVS, and OEB. An earlier FEOL run aborted inside KLayout after writing a report with no violations. The rerun passed.

The slow corner still has slew and capacitance violations inside `pll_ctrl`. At `max_ss_100C_1v60` the wrapper STA counts 9 slew and 3 cap violations, all on `u_pll_ctrl` pins. LibreLane's closing checker does not fail the flow for them. Clock-leaf fanout above 10 is the same leaf-buffer exception the ROM reference design accepts. `CF_PLL_100M` has no liberty, so nothing is timed through the PLL.

GitHub will not take a blob over 100 MB, and this repo does not use Git LFS. These files stay local and are rebuilt by `cf harden user_project_wrapper`:

- `gds/user_project_wrapper.gds` (142 MB)
- `mag/user_project_wrapper.mag`
- `def/user_project_wrapper.def`
- `verilog/gl/user_project_wrapper.v`

`scripts/make_pll_sim.py` writes `verilog/gl/user_project_wrapper.sim.v` from that netlist. It is local as well.

## Layout of the controller

`openlane/pll_ctrl` is 400 × 300 µm, met3 and below, so the wrapper keeps met4 and met5. The SDC has six asynchronous clocks. The Wishbone clock is 25 ns. `pll_out` is constrained at 8 ns.

## IP behaviour this design is built around

- `pd`, `pd_vdd`, or `reset` high forces `pll_out`, `lock_out`, `setb_buf`, `p_ctr_out`, and `q_ctr_out` low in the behavioral model.
- With those low, `lock_out` rises after eight reference edges. The model does this even when `p` or `q` is zero. The controller does not treat that as lock.
- `pll_out` toggles at `f_ref * p / q`, and the model truncates the half-period to a whole nanosecond. `p_ctr_out` toggles every `p` edges of `pll_out`. `q_ctr_out` toggles every `q` edges of the reference. The two monitor frequencies match when the loop is locked.
- The model does not drop lock if `p` or `q` changes on the fly, and it does not drop lock if the reference stops. The staged registers and the meter are there because of that.
- `icpsel`, `vco_gain`, `delay`, `lock_wait`, `test`, `trim_b`, and `VctrlIO` are wired and not modeled.
- The catalog port is named `ref`. That is a SystemVerilog keyword, so RTL simulation uses `verilog/rtl/CF_PLL_100M_sim.v` (`scripts/make_pll_sim.py`). `verilog/rtl/cf_pll_sim_define.vh` is included first and the wrapper connects `.ref_pin`. Synthesis connects the escaped catalog port. The hardened netlist keeps `.ref(`, and gate-level simulation uses the escaped copy `verilog/gl/user_project_wrapper.sim.v`.
