# Programming the PLL

`p` and `q` are written to the pins as the number the behavioral model divides by. `q` is four bits, so the largest value is 15. If ChipFoundry confirms the PSoC encoding, set `CF_PLL_Q_MINUS_ONE` to 1 in `fw/cf_pll_demo.h`. The driver then writes `q - 1`.

The limits used to accept a pair are the PSoC 3 limits, with the catalog 100 MHz ceiling:

- `p` from 8 to 255
- `q` from 1 to 15
- `f_ref / q` from 1 to 3 MHz
- `f_ref * p / q` from 24 to 100 MHz

`make plan` runs `pll/pll_plan.py`, which flags a pair as model-exact when the half-period is a whole number of nanoseconds. The model truncates anything else, so a legal pair can still be off by a nanosecond in simulation. On silicon the meter is the measurement. The model is not.

## Two examples

40 MHz Wishbone clock to 100 MHz. `p = 35`, `q = 14`. The phase detector sees 40/14 = 2.86 MHz. The half-period is exactly 5 ns. This is the reset value of `DIV` (`0xE23`).

10 MHz on GPIO 36 to 100 MHz. `p = 40`, `q = 4`. The phase detector sees 2.5 MHz. The same reference with `p = 25`, `q = 4` gives 62.5 MHz, half-period 8 ns.

`fw/pll_points.h` is the table the firmware sweeps. `verilog/dv/golden/pll_points.py` is the same table for the block tests.

## Bring-up

The PLL comes out of reset held: `PD`, `PD_VDD`, and `RESET` are 1. The analog supply on `analog_io[28]` (GPIO 35) and the bias on `analog_io[26]` (GPIO 33) have to be up before the hold is released. `VctrlIO` is `analog_io[27]` (GPIO 34). What those pads must be driven to is an open question in [ip_issues.md](ip_issues.md).

From firmware, with the header in `fw/cf_pll_demo.h`:

1. `cf_pll_config(ref, p, q, ana)` while the block is held. This writes the reference select, the dividers, and the analog word.
2. `cf_pll_start(spins)` drops `PD` and `PD_VDD`, then `RESET`, and polls `READY`.
3. `cf_pll_measure(win, counts)` reads the four counters.
4. `cf_pll_check_ratio` checks `FM_PLL / FM_REF` against `p / q`, and checks that `FM_PCTR` and `FM_QCTR` agree. Those two monitors toggle every `p` and `q` edges, so their posedge rates match when the loop is locked.
5. `cf_pll_clkout(div)` enables GPIO 37. The divider is `pll_out / (2 * (div + 1))`. Reset `div` is 1, which is 25 MHz from a 100 MHz `pll_out`. The pin is held low until the enable, and the new divider is captured only while the output is off.

A write of `p`, `q`, or the reference select while the PLL is running does not reach the pins. `CFG_PENDING` is set. Assert `RESET` or `PD`, then the staged value is what the pins show.

`LOCK_TIME` is the Wishbone cycles from the release to the first filtered lock. The default filter is 256 cycles, 6.4 µs at 40 MHz, on top of the analog lock time. The model locks in eight reference edges and then the filter. Silicon lock is up to about 250 µs on the PSoC part this macro comes from. The default timeout is 16384 cycles, about 410 µs.

If `READY_FREQ_EN` is set, `READY` waits for a compare as well. Write `FM_MIN` and `FM_MAX` around the expected `FM_PLL` count, set `CMP_EN`, and start a measurement.

## What the model will not show

Stopping the reference does not clear `lock_out` in the model. `q = 0` still raises `lock_out`. The controller ignores that lock: `LOCK_Q` requires a nonzero `p` and `q` and a reference that is not the stopped select, so both of those cases end in `LOCK_TIMEOUT`. A real loss of lock, or an intentional `RESET` after lock, sets `LOCK_LOST` and drops `READY` until the sticky bit is cleared. The frequency meter is the check that still works when the model holds lock: a stopped `pll_out` sets `CH_DEAD` for that channel and returns 0.
