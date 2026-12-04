# CF_PLL_100M 0.2.0 intake

The catalog package is `ip/CF_PLL_100M`. This note is what that package actually contains. Nothing here was edited in the IP GDS. A change to the leaf needs a yes from ChipFoundry first.

## What was run

- `ip/CF_PLL_100M/verify/beh_model/run_tb.sh` passes. That is the vendor behavioral test: power-down holds the outputs low, lock rises after the reference returns, and `pll_out` toggles.
- The core GDS was read with KLayout. `netgen` is not installed on this machine. The same compare `cf precheck` runs (B7) is the one that will show whether the missing well labels fail LVS.

## No `nwl` or `sub` labels

`hdl/gl/CF_PLL_100M.v` ties the core well pins to the customer rails:

```verilog
.nwl(vpwr),
.sub(vgnd),
```

`layout/lef/CF_PLL_100M_core.lef` has `nwl` and `sub` ports on met1. `layout/gds/CF_PLL_100M_core.gds` has text for every signal pin and for `vpwr`, `vgnd`, and `vpwr_int`. It has no text `nwl` and no text `sub`. The core has 39 labels. Those two names are not among them.

Precheck on 4 Dec 2026 confirmed it. The extract of `H2_CF_PLL_100M_core` has no `nwl` or `sub` pin. The catalog wrap still ties `.nwl(vpwr)` and `.sub(vgnd)`, so the schematic supply nets have two pins and the layout nets have one. Netgen then adds `proxynwl` and `proxysub`. `CF_PLL_100M` was 41 layout nets against 39 schematic nets, and the top failed with it. `lvs/user_project_wrapper/CF_PLL_100M.v` and `CF_PLL_100M_core.v` are the precheck copies. They omit those pins. The catalog files are unchanged. A harden LVS that black-boxes the whole macro does not see the tie.

## `vpwr_int` has no legal approach

The pin, in core coordinates, is met1 `RECT 41.745 104.975 43.700 106.305`. The wrap places the core at (15, 15), so the wrap pin is `RECT 56.745 119.975 58.700 121.305`.

On that rectangle the core GDS has:

| Layer | What it is |
|---|---|
| 68/20 | the met1 pin drawing |
| 67/10 | li1 obstruction over the whole pin |
| 69/10 | met2 obstruction over the whole pin |
| 70/10 | met3 obstruction over the whole pin |

A via up from the pin is blocked. The wrap LEF then blocks met1 on the west halo from y = 0 to y = 184.11, which includes this pin's y. The pin is not on the halo. There is no metal path to it that the core obstruction allows.

`scripts/pll_abstract/make_pll_lef.py` writes `openlane/user_project_wrapper/CF_PLL_100M_keepout.lef`. It blocks met1, met2, and met3 over the core and cuts one met1 slot from the west edge to the pin, splitting the halo obstruction around y = 119.60 to 121.70. That slot is so place and route has somewhere to land. It is not a claim that the real leaf has that slot. The keepout check allows that same rectangle and fails on any other wrapper metal on li1–met3 over the core.

## The wrap LEF leaves the core open

`layout/lef/CF_PLL_100M.lef` obstructs li1 everywhere and met1/met2 only in the 15 µm halo. met3 is not obstructed. The analog leaf is 423.405 × 354.06 µm inside that halo. A route the wrap LEF accepts over the interior sits on the real leaf after ChipFoundry substitutes it. The keepout LEF is what the wrapper harden uses instead.

## No timing model

`timing/lib` is empty. There is no SDF. The behavioral model is the functional reference and it is not silicon-verified. `pd`, `pd_vdd`, or `reset` high clears the outputs. Otherwise `lock_out` rises after eight `ref` edges, for any `p` and `q`, and `pll_out` runs at `ref * p / q` with the half-period truncated to a whole nanosecond. Changing `p` or `q` while running does not drop lock in the model. Stopping `ref` does not drop lock either. Charge-pump, VCO gain, delay, test, trim, and `VctrlIO` do nothing in the model.

## `ref` is a SystemVerilog keyword

Icarus `-g2012`, which caravel-cocotb uses, rejects the port name `ref`. `scripts/make_pll_sim.py` writes `verilog/rtl/CF_PLL_100M_sim.v` with that port renamed to `ref_pin`. `verilog/rtl/cf_pll_sim_define.vh` is the first file in the RTL cocotb include list, so the wrapper connects `.ref_pin`. Synthesis does not include that header and connects the escaped catalog port `.\ref `. The hardened netlist prints `.ref(`, which precheck LVS connects and Icarus rejects. The script therefore leaves `verilog/gl/user_project_wrapper.v` alone and writes the escaped connection only in `verilog/gl/user_project_wrapper.sim.v`.

## Divider width

`q` is four bits, so the largest code is 15. PSoC 3 documents Q up to 16. PSoC also writes the register as `qDiv - 1`. The catalog README and the behavioral model use the value directly. `CF_PLL_Q_MINUS_ONE` in `fw/cf_pll_demo.h` is the switch. It is 0.

## Open questions for ChipFoundry

1. How should `vpwr_int` be routed, given the obstructions above?
2. The missing `nwl` and `sub` labels do fail precheck LVS against the catalog wrap. The extract has no tie. Is the tie present in the vault GDS?
3. Is `q` the divider, or the divider minus one?
4. What are the legal `p`, `q`, and output-frequency ranges? This design uses the PSoC 3 phase-detector window, 1–3 MHz, `p` from 8 to 255, `q` from 1 to 15, and an output from 24 to 100 MHz. The 100 MHz ceiling is the catalog claim. PSoC 3 itself stops at 67 MHz.
5. What values should `icpsel`, `vco_gain`, `delay`, `lock_wait`, `trim_b`, and `test` take? The reset image is `icpsel = 1`, `trim_b = 1`, and the rest 0, from the PSoC charge-pump recommendation. It is not confirmed.
6. What does `i_in` need, and is `vpwr_int` through a Caravel `analog_io` pad acceptable? That pad has series resistance.
7. When will a liberty file ship?
