# Clocks and crossings

`pll_ctrl` has six clocks. None of them is synchronous to another.

| Clock | Where | Period used for timing |
|---|---|---|
| `wb_clk_i` | CSRs, lock monitor, meter control | 25 ns |
| `user_clock2` | Reference choice 1 | 25 ns |
| GPIO 36 | Reference choice 2 | 20 ns in the constraint, any board period in use |
| `pll_out` | Meter channel and `CLK_OUT` | 8 ns, which is margin past 100 MHz |
| `p_ctr_out` | Meter channel | 20 ns |
| `q_ctr_out` | Meter channel | 20 ns |

On a Caravel chip that has not enabled the housekeeping DLL, `user_clock2` is the same external clock as `wb_clk_i`. The mux is still a separate path. The constraint treats them as asynchronous because firmware can turn the DLL on.

## Reference mux

`sky130_fd_sc_hd` has no clock-mux cell. `pll_refmux` is three `sky130_fd_sc_hd__mux2_1` cells, kept so synthesis does not turn them into a LUT. The select is the active reference code. It changes only while `PD`, `PD_VDD`, or `RESET` is high, so a glitch on the switch happens while the PLL is held. Select 3 forces the reference low.

The SDC false-paths the mux output and the quasi-static controls (`p`, `q`, `pd`, `reset`, the analog bits). Those outputs are not sampled by a flip-flop in this macro.

## Lock and setb

`lock_out` and `setb_buf` go through `cdc_sync2`, two flip-flops in the Wishbone domain. The level is what is synchronized. A one-cycle glitch on `lock_out` can be dropped. `LOCK_Q` then counts `LOCK_FILTER` Wishbone cycles of the synchronized lock, so a single sampled glitch does not qualify.

`wb_rst_i` is synchronous to `wb_clk_i` and asynchronous to `pll_out`, `p_ctr_out`, and `q_ctr_out`. The meter channels and the output divider use it as an async reset, because those clocks may be stopped when Wishbone reset is released. Verilator's `SYNCASYNCNET` warning is waived on `wb_rst_i` for that reason.

## Frequency meter

One Wishbone gate is high for `FM_WIN` cycles. Each channel has two flip-flops on that gate in its own clock. The rising edge clears the counter and counting starts. The falling edge freezes it.

The channel's gate is synchronized back into Wishbone. The count is copied only after that echo has fallen, which is at least two Wishbone cycles after the counter stopped, so the 24-bit word is stable. There is no gray code.

If the echo of the rising edge never comes, or the echo of the falling edge never comes, the channel is dead. The wait is 2048 Wishbone cycles, 51.2 µs at 40 MHz. That covers two periods of a monitor clock down to about 40 kHz. A stopped clock reads 0 and sets its `CH_DEAD` bit. The window still ends, so a dead channel does not hold `FM_BUSY` forever.

`CLK_OUT` synchronizes `CLKOUT_EN` with two flip-flops in the `pll_out` domain. The divider value is loaded only while that synchronized enable is low, and the pin is held low in that state. Turning the output on does not produce a short pulse. The frequency is `pll_out / (2 * (DIV + 1))`.

## pll_ready

`pll_ready` is combinational in the Wishbone domain from `LOCK_Q`, the hold bits, `LOCK_LOST`, and optionally `FREQ_OK`. GPIO 32 is that signal when `READY_PIN_EN` is set. The next project can use it to switch a clock: it falls in the same Wishbone cycle the filtered lock is lost, without waiting for firmware. Firmware still has to clear `LOCK_LOST` before it will rise again.
