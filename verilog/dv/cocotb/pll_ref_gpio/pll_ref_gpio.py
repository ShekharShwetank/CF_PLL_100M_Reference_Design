import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from caravel_cocotb.caravel_interfaces import UART, report_test
import cocotb

from pll_io import field, gpio_clock, pll_test_configure


def _counts(line):
    parts = (line or "").replace("PLL", " ").replace("REF", " ").split()
    nums = []
    for part in parts:
        try:
            nums.append(int(part, 16))
        except ValueError:
            continue
    return nums


@cocotb.test()
@report_test
async def pll_ref_gpio(dut):
    caravel = await pll_test_configure(dut, timeout_cycles=8_000_000)
    uart = UART(caravel)
    stop = {"v": False}
    half = {"v": 50}
    cocotb.start_soon(gpio_clock(caravel, 36, half, stop))
    await caravel.wait_mgmt_gpio(1)
    first = await uart.get_line()
    second = await uart.get_line()
    stop["v"] = True
    for line, p, q in ((first, 40, 4), (second, 25, 4)):
        nums = _counts(line)
        if len(nums) < 2 or nums[1] == 0:
            cocotb.log.error(f"[TEST] '{line}'")
            return
        pll, ref = nums[0], nums[1]
        # 10 MHz reference, 2000-cycle window: ref count is about 500.
        if abs(ref - 500) > 80:
            cocotb.log.error(f"[TEST] ref {ref} from '{line}'")
            return
        target = ref * p
        got = pll * q
        if abs(got - target) > target // 10 + 80:
            cocotb.log.error(f"[TEST] ratio '{line}'")
            return
    cocotb.log.info("[TEST] Pass")
