import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import accept, field, period_ns, pll_test_configure


@cocotb.test()
@report_test
async def pll_lock_wbclk(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=3_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    time_line = await uart.get_line()
    stat_line = await uart.get_line()
    clk_line = await uart.get_line()
    lock_time = field(time_line)
    status = field(stat_line)
    if lock_time is None or not 64 <= lock_time <= 8000:
        cocotb.log.error(f"[TEST] TIME '{time_line}'")
        return
    if status is None or (status & 0x4) == 0:
        cocotb.log.error(f"[TEST] STAT '{stat_line}'")
        return
    if not accept(clk_line, "CLK"):
        cocotb.log.error(f"[TEST] CLK '{clk_line}'")
        return
    # DIV 4 of 100 MHz is 10 MHz, period 100 ns.
    period = await period_ns(caravel, 37, edges=4)
    if period is None or abs(period - 100) > 40:
        cocotb.log.error(f"[TEST] CLK_OUT period {period}")
        return
    cocotb.log.info(f"[TEST] Pass period {period:.1f} ns")
