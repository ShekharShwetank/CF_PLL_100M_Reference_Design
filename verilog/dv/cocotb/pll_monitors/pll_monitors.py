import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb
from cocotb.triggers import RisingEdge

from pll_io import field, pll_test_configure


@cocotb.test()
@report_test
async def pll_monitors(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=6_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    pctr = field(await uart.get_line())
    qctr = field(await uart.get_line())
    if pctr is None or qctr is None or abs(pctr - qctr) > 8:
        cocotb.log.error(f"[TEST] monitors {pctr} {qctr}")
        return
    toggles = 0
    prev = None
    for _ in range(2000):
        await RisingEdge(caravel.clk)
        bit = 1 if caravel.monitor_gpio(31).binstr == "1" else 0
        if prev is not None and bit != prev:
            toggles += 1
        prev = bit
    if toggles < 2:
        cocotb.log.error(f"[TEST] MON toggles {toggles}")
        return
    cocotb.log.info("[TEST] Pass")
