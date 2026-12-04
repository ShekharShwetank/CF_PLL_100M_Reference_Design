import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import field, pll_test_configure


@cocotb.test()
@report_test
async def pll_ref_uclk2(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=4_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    count = field(await uart.get_line())
    # 100 MHz over 2000 Wishbone cycles is 5000 counts.
    if count is None or abs(count - 5000) > 250:
        cocotb.log.error(f"[TEST] count {count}")
        return
    cocotb.log.info("[TEST] Pass")
