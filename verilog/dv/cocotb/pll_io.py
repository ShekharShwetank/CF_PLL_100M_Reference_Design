"""GPIO helpers shared by the chip-level PLL tests."""

from caravel_cocotb.caravel_interfaces import test_configure
from cocotb.triggers import ClockCycles, RisingEdge, Timer


# GPIO 36 is the reference input. A floating pad is X at gate level, and X
# on the reference mux poisons pll_out once that source is selected.
IDLE_INPUTS = {36: 0}


async def pll_test_configure(dut, timeout_cycles):
    env = await test_configure(dut, timeout_cycles=timeout_cycles, start_up=False)
    for pin, level in IDLE_INPUTS.items():
        env.drive_gpio_in(pin, level)
    await env.power_up()
    await env.disable_csb()
    await env.reset()
    await env.disable_bins(ignore_bins=[3, 4, *IDLE_INPUTS])
    await ClockCycles(env.clk, 10)
    return env


def accept(line, token):
    text = (line or "").strip()
    return token in text or token[:-1] in text


def field(line):
    parts = (line or "").strip().split()
    if len(parts) < 2:
        return None
    try:
        return int(parts[-1], 16)
    except ValueError:
        return None


async def gpio_clock(env, pin, half_ns, stop):
    """Toggle a GPIO until stop['v'] is set. half_ns is a mutable dict."""
    level = 0
    while not stop["v"]:
        level ^= 1
        env.drive_gpio_in(pin, level)
        # caravel-cocotb's Docker image is cocotb 1.9, which spells this units.
        await Timer(int(half_ns["v"]), units="ns")


async def period_ns(env, pin, edges=4):
    """Average period of a GPIO, in nanoseconds, using the Wishbone clock."""
    period = 25.0
    seen = 0
    last = None
    total = 0.0
    guard = 0
    prev = None
    while seen < edges and guard < 200000:
        await RisingEdge(env.clk)
        guard += 1
        bit = 1 if env.monitor_gpio(pin).binstr == "1" else 0
        if prev == 0 and bit == 1:
            if last is not None:
                total += (guard - last) * period
                seen += 1
            last = guard
        prev = bit
    if seen == 0:
        return None
    return total / seen
