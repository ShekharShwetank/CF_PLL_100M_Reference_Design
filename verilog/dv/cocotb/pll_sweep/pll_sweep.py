import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import pll_test_configure


@cocotb.test()
@report_test
async def pll_sweep(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=6_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    saw = False
    for _ in range(8):
        line = (await uart.get_line() or "").strip()
        if line.startswith("FAIL"):
            cocotb.log.error(f"[TEST] {line}")
            return
        if line.startswith("PT"):
            parts = line.split()
            count = int(parts[-1], 16)
            # The Wishbone point is 100 MHz over 4000 cycles: 10000 counts.
            if abs(count - 10000) > 400:
                cocotb.log.error(f"[TEST] {line}")
                return
            saw = True
        if line.startswith("SKIP") and saw:
            break
    if not saw:
        cocotb.log.error("[TEST] no Wishbone point")
        return
    cocotb.log.info("[TEST] Pass")
