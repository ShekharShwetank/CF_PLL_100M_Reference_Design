import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import pll_test_configure


def _hexes(line):
    out = []
    for part in (line or "").split():
        try:
            out.append(int(part, 16))
        except ValueError:
            continue
    return out


@cocotb.test()
@report_test
async def pll_interlock(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=4_000_000)
    uart = UART(caravel)
    await caravel.wait_mgmt_gpio(1)
    running = _hexes(await uart.get_line())
    held = _hexes(await uart.get_line())
    if len(running) < 2 or (running[0] & 0xFF) != 35 or (running[1] & (1 << 5)) == 0:
        cocotb.log.error(f"[TEST] running {running}")
        return
    if len(held) < 1 or (held[0] & 0xFFF) != ((4 << 8) | 40):
        cocotb.log.error(f"[TEST] held {held}")
        return
    cocotb.log.info("[TEST] Pass")
