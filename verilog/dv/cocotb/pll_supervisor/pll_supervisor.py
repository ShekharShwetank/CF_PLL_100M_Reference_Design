import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import field, pll_test_configure


@cocotb.test()
@report_test
async def pll_supervisor(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=6_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    ferr = field(await uart.get_line())
    lost = field(await uart.get_line())
    if ferr is None or (ferr & (1 << 19)) == 0:
        cocotb.log.error(f"[TEST] FERR {ferr}")
        return
    if lost is None or (lost & (1 << 16)) == 0 or (lost & (1 << 2)) != 0:
        cocotb.log.error(f"[TEST] LOST {lost}")
        return
    cocotb.log.info("[TEST] Pass")
