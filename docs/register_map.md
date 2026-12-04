# Register map

Wishbone base `0x3000_0000`. Every register is one word. A write to a read-only register is acknowledged and ignored.

| Offset | Name | Access | Reset | Contents |
|---|---|---|---|---|
| `0x00` | `ID` | R | `0x504C4C01` | |
| `0x04` | `CTRL` | RW | `0x00010007` | See below. `REF_SEL` is staged. |
| `0x08` | `DIV` | RW | `0x00000E23` | Staged `Q` in `[11:8]` (14), staged `P` in `[7:0]` (35). |
| `0x0C` | `ANA` | RW | `0x00100001` | Staged analog controls. |
| `0x10` | `ACTIVE` | R | held, p=35, q=14 | The values on the pins. |
| `0x14` | `STATUS` | RW1C | `0` | Live bits and sticky bits. |
| `0x18` | `IRQ_EN` | RW | `0` | Mask for the sticky bits. Same bit positions. |
| `0x1C` | `LOCK_FILTER` | RW | 256 | Wishbone cycles of lock before `LOCK_Q`. Zero means 1. |
| `0x20` | `LOCK_TIMEOUT` | RW | 16384 | Cycles from release to `LOCK_Q` before `LOCK_TIMEOUT`. About 410 µs at 40 MHz. Zero means 1. |
| `0x24` | `LOCK_TIME` | R | `0` | Cycles from release to the first `LOCK_Q` of that run. Clears on the next hold. |
| `0x28` | `FM_CTRL` | RW | `0` | `[0]` `START` self-clears, `[1]` `CONT`, `[2]` `CMP_EN`. |
| `0x2C` | `FM_WIN` | RW | 4000 | Gate length in Wishbone cycles. 4000 is 100 µs, so a PLL count divided by 100 is MHz. Zero means 1. |
| `0x30` | `FM_MIN` | RW | `0` | Low compare limit for `FM_PLL`. |
| `0x34` | `FM_MAX` | RW | `0` | High compare limit for `FM_PLL`. |
| `0x38` | `FM_PLL` | R | `0` | Posedges of `pll_out` in the last window. |
| `0x3C` | `FM_REF` | R | `0` | Posedges of the reference. |
| `0x40` | `FM_PCTR` | R | `0` | Posedges of `p_ctr_out`. |
| `0x44` | `FM_QCTR` | R | `0` | Posedges of `q_ctr_out`. |
| `0x48` | `CLKOUT_DIV` | RW | 1 | Output is `pll_out / (2 * (DIV + 1))`. Captured only while `CLKOUT_EN` is low. |

## CTRL

| Bits | Name | Reset | Notes |
|---|---|---|---|
| 0 | `PD` | 1 | Power-down to the PLL. Takes effect immediately. |
| 1 | `PD_VDD` | 1 | Supply power-down. Immediate. |
| 2 | `RESET` | 1 | PLL reset. Immediate. |
| 5:4 | `REF_SEL` | 0 | Staged. 0 = `wb_clk_i`, 1 = `user_clock2`, 2 = GPIO 36, 3 = stopped. |
| 8 | `CLKOUT_EN` | 0 | |
| 9 | `MON_EN` | 0 | |
| 14:12 | `MON_SEL` | 0 | 0 lock, 1 `setb_buf`, 2 `p_ctr_out`, 3 `q_ctr_out`, 4 reference, 5 `pll_ready`, 6 meter gate. |
| 16 | `READY_PIN_EN` | 1 | GPIO 32 follows `pll_ready` when this is set. |
| 17 | `READY_FREQ_EN` | 0 | `pll_ready` also requires `FREQ_OK`. |

`HELD` is `PD | PD_VDD | RESET`. While held, a write of `DIV`, `ANA`, or `REF_SEL` reaches the pins on that write. While running, the write stays staged and `CFG_PENDING` is set until the next hold.

## ANA

| Bits | Name | Reset |
|---|---|---|
| 2:0 | `ICPSEL` | 1 |
| 4:3 | `VCO_GAIN` | 0 |
| 6:5 | `DELAY` | 0 |
| 8:7 | `LOCK_WAIT` | 0 |
| 18:16 | `TEST` | 0 |
| 20 | `TRIM_B` | 1 |

`i_in` and `VctrlIO` are analog pads, not bits in this register.

## STATUS

Live:

| Bit | Name |
|---|---|
| 0 | `LOCK` — synchronized `lock_out` |
| 1 | `LOCK_Q` — lock held for `LOCK_FILTER` cycles, with `p` and `q` nonzero and the reference not stopped |
| 2 | `READY` — `pll_ready` |
| 3 | `SETB` — synchronized `setb_buf` |
| 4 | `HELD` |
| 5 | `CFG_PENDING` |
| 6 | `FM_BUSY` |
| 7 | `FREQ_OK` — last compare passed |
| 11:8 | `CH_DEAD` — PLL, REF, PCTR, QCTR in bits 0..3 of this field |

Sticky, cleared by writing 1:

| Bit | Name |
|---|---|
| 16 | `LOCK_LOST` |
| 17 | `LOCK_TIMEOUT` |
| 18 | `FM_DONE` |
| 19 | `FREQ_ERR` |
| 20 | `LOCK_ACQ` |

`pll_ready` is `LOCK_Q` and running and not `LOCK_LOST` and (`FREQ_OK` or not `READY_FREQ_EN`). It stays low after a loss until software clears `LOCK_LOST`. `user_irq[0]` is the OR of the sticky bits that are enabled in `IRQ_EN`.

## ACTIVE

| Bits | Name |
|---|---|
| 7:0 | `p` on the pins |
| 11:8 | `q` on the pins |
| 13:12 | reference select on the pins |
| 16 | `HELD` |
