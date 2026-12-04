import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import accept, pll_test_configure


@cocotb.test()
@report_test
async def pll_smoke(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=2_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    ident = await uart.get_line()
    ctrl = await uart.get_line()
    div = await uart.get_line()
    if not accept(ident, "504C4C01"):
        cocotb.log.error(f"[TEST] ID '{ident}'")
        return
    if not accept(ctrl, "00010007"):
        cocotb.log.error(f"[TEST] CTRL '{ctrl}'")
        return
    if not accept(div, "00000E23"):
        cocotb.log.error(f"[TEST] DIV '{div}'")
        return
    cocotb.log.info("[TEST] Pass")
