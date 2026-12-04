"""Block-level checks for pll_ctrl plus the CF_PLL_100M behavioral model."""

import sys
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.handle import Force, Release
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotb.utils import get_sim_time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "verilog" / "dv" / "golden"))
import pll_points as points  # noqa: E402

BASE = 0x30000000
ID, CTRL, DIV, ANA, ACTIVE, STATUS = [BASE + 4 * n for n in range(6)]
IRQ, FILT, TMO, TIME, FM, WIN, FMIN, FMAX = [BASE + 4 * n for n in range(6, 14)]
CPLL, CREF, CP, CQ, CDIV = [BASE + 4 * n for n in range(14, 19)]

LOCK = 1 << 0
LOCK_Q = 1 << 1
READY = 1 << 2
SETB = 1 << 3
HELD = 1 << 4
PENDING = 1 << 5
BUSY = 1 << 6
FREQ_OK = 1 << 7
LOST = 1 << 16
TIMEOUT = 1 << 17
FM_DONE = 1 << 18
FREQ_ERR = 1 << 19
ACQ = 1 << 20
STICKY = LOST | TIMEOUT | FM_DONE | FREQ_ERR | ACQ

CTRL_RESET = 0x00010007
DIV_RESET = (14 << 8) | 35
ANA_RESET = 0x00100001


def _int(value):
    try:
        return int(value)
    except ValueError:
        return -1


async def ref_clock(dut):
    while True:
        half = int(getattr(dut, "_ref_half_ns", 50))
        dut.ref_pad.value = 1
        await Timer(half, unit="ns")
        dut.ref_pad.value = 0
        await Timer(half, unit="ns")


async def reset(dut):
    dut._ref_half_ns = 50
    # Cocotb cancels tasks when a test ends, so every test starts its clocks.
    cocotb.start_soon(Clock(dut.wb_clk_i, 25, unit="ns").start())
    cocotb.start_soon(Clock(dut.user_clock2, 25, unit="ns").start())
    cocotb.start_soon(ref_clock(dut))
    dut.wb_rst_i.value = 1
    dut.wbs_cyc_i.value = 0
    dut.wbs_stb_i.value = 0
    dut.wbs_we_i.value = 0
    dut.wbs_sel_i.value = 0
    dut.wbs_dat_i.value = 0
    dut.wbs_adr_i.value = 0
    await ClockCycles(dut.wb_clk_i, 5)
    dut.wb_rst_i.value = 0
    await ClockCycles(dut.wb_clk_i, 2)


async def wb(dut, addr, write=False, data=0):
    dut.wbs_adr_i.value = addr
    dut.wbs_dat_i.value = data
    dut.wbs_sel_i.value = 0xF
    dut.wbs_we_i.value = 1 if write else 0
    dut.wbs_cyc_i.value = 1
    dut.wbs_stb_i.value = 1
    seen = None
    for _ in range(4000):
        await RisingEdge(dut.wb_clk_i)
        if _int(dut.wbs_ack_o.value) == 1:
            seen = _int(dut.wbs_dat_o.value)
            break
    dut.wbs_stb_i.value = 0
    dut.wbs_cyc_i.value = 0
    dut.wbs_we_i.value = 0
    await RisingEdge(dut.wb_clk_i)
    if seen is None:
        raise AssertionError("Wishbone timeout at 0x%08X" % addr)
    return seen


async def hold(dut):
    ctrl = await wb(dut, CTRL)
    await wb(dut, CTRL, write=True, data=ctrl | 0x7)


async def program(dut, ref, p, q):
    await hold(dut)
    ctrl = await wb(dut, CTRL)
    ctrl = (ctrl & ~(0x3 << 4)) | ((ref & 0x3) << 4) | 0x7
    await wb(dut, CTRL, write=True, data=ctrl)
    await wb(dut, DIV, write=True, data=((q & 0xF) << 8) | (p & 0xFF))
    await wb(dut, STATUS, write=True, data=STICKY)


async def release(dut):
    ctrl = await wb(dut, CTRL)
    await wb(dut, CTRL, write=True, data=(ctrl | 0x4) & ~0x3)
    ctrl = await wb(dut, CTRL)
    await wb(dut, CTRL, write=True, data=ctrl & ~0x7)


async def wait_status(dut, mask, cycles=30000):
    last = 0
    for _ in range(cycles):
        last = await wb(dut, STATUS)
        if last & mask:
            return last
    raise AssertionError("status 0x%08X never set 0x%X" % (last, mask))


async def measure(dut, win=4000):
    await wb(dut, WIN, write=True, data=win)
    await wb(dut, STATUS, write=True, data=FM_DONE | FREQ_ERR)
    await wb(dut, FM, write=True, data=0x1)
    await wait_status(dut, FM_DONE, cycles=win + 8000)
    return [await wb(dut, reg) for reg in (CPLL, CREF, CP, CQ, STATUS)]


def near(got, exp, tol, what):
    if abs(got - exp) > tol:
        raise AssertionError("%s got %d expected %d +/- %d" % (what, got, exp, tol))


@cocotb.test()
async def reset_defaults(dut):
    await reset(dut)
    if await wb(dut, ID) != 0x504C4C01:
        raise AssertionError("ID")
    if await wb(dut, CTRL) != CTRL_RESET:
        raise AssertionError("CTRL 0x%08X" % await wb(dut, CTRL))
    if await wb(dut, DIV) != DIV_RESET:
        raise AssertionError("DIV")
    if await wb(dut, ANA) != ANA_RESET:
        raise AssertionError("ANA 0x%08X" % await wb(dut, ANA))
    active = await wb(dut, ACTIVE)
    if (active & 0xFFF) != DIV_RESET or not (active & (1 << 16)):
        raise AssertionError("ACTIVE 0x%08X" % active)
    if await wb(dut, FILT) != 256 or await wb(dut, TMO) != 16384:
        raise AssertionError("lock limits")
    if await wb(dut, WIN) != 4000 or await wb(dut, CDIV) != 1:
        raise AssertionError("meter/divider reset")
    await wb(dut, FILT, write=True, data=32)
    await wb(dut, IRQ, write=True, data=1 << 16)
    if await wb(dut, FILT) != 32 or await wb(dut, IRQ) != (1 << 16):
        raise AssertionError("writeback")


@cocotb.test()
async def interlock(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, point["ref_sel"], point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    await wb(dut, DIV, write=True, data=(4 << 8) | 40)
    active = await wb(dut, ACTIVE)
    if (active & 0xFF) != point["p"] or not (await wb(dut, STATUS) & PENDING):
        raise AssertionError("staged write reached the pins")
    await hold(dut)
    await ClockCycles(dut.wb_clk_i, 2)
    active = await wb(dut, ACTIVE)
    if (active & 0xFFF) != ((4 << 8) | 40) or (await wb(dut, STATUS) & PENDING):
        raise AssertionError("hold did not apply the staged pair")


@cocotb.test()
async def start_and_lock_time(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    status = await wait_status(dut, READY)
    if not (status & LOCK_Q and status & SETB and status & ACQ):
        raise AssertionError("status 0x%08X" % status)
    lock_time = await wb(dut, TIME)
    if not 64 <= lock_time <= 4000:
        raise AssertionError("LOCK_TIME %d" % lock_time)
    if _int(dut.ready.value) != 1:
        raise AssertionError("READY pin")


@cocotb.test()
async def user_clock_reference(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 1, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    counts = await measure(dut, 2000)
    near(counts[0], 5000, 30, "user_clock2 pll count")


@cocotb.test()
async def lock_filter_chatter(dut):
    await reset(dut)
    await wb(dut, FILT, write=True, data=64)
    await wb(dut, TMO, write=True, data=300)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await ClockCycles(dut.wb_clk_i, 20)
    for _ in range(400):
        dut.u_pll.lock_out.value = Force(0)
        await RisingEdge(dut.wb_clk_i)
        dut.u_pll.lock_out.value = Force(1)
        await RisingEdge(dut.wb_clk_i)
    status = await wb(dut, STATUS)
    dut.u_pll.lock_out.value = Release()
    if status & LOCK_Q or not (status & TIMEOUT):
        raise AssertionError("chatter status 0x%08X" % status)


@cocotb.test()
async def lock_timeout_no_ref(dut):
    await reset(dut)
    await wb(dut, TMO, write=True, data=128)
    await program(dut, 3, 35, 14)
    await release(dut)
    status = await wait_status(dut, TIMEOUT, cycles=2000)
    if status & READY:
        raise AssertionError("ready with the reference stopped")


@cocotb.test()
async def lock_timeout_q0(dut):
    await reset(dut)
    await wb(dut, TMO, write=True, data=128)
    await program(dut, 0, 35, 0)
    await release(dut)
    status = await wait_status(dut, TIMEOUT, cycles=2000)
    if status & LOCK_Q:
        raise AssertionError("qualified lock with q = 0")


@cocotb.test()
async def meter_channels(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    win = 4000
    pll, ref, pct, qct, _ = await measure(dut, win)
    near(pll, point["f_out"] * win // points.WB_HZ, 40, "pll")
    near(ref, point["f_ref"] * win // points.WB_HZ, 20, "ref")
    exp_div = point["f_out"] * win // points.WB_HZ // (2 * point["p"])
    near(pct, exp_div, 4, "p_ctr")
    near(qct, exp_div, 4, "q_ctr")
    if abs(pct - qct) > 4:
        raise AssertionError("divider monitors %d vs %d" % (pct, qct))


@cocotb.test()
async def meter_gpio_refs(dut):
    await reset(dut)
    for name in ("gpio_100", "gpio_62m5", "gpio_12m5_100"):
        point = next(row for row in points.POINTS if row["name"] == name)
        dut._ref_half_ns = int(1e9 / point["f_ref"] / 2)
        await program(dut, 2, point["p"], point["q"])
        await release(dut)
        await wait_status(dut, READY)
        win = 2000
        pll, ref, _, _, _ = await measure(dut, win)
        near(ref, point["f_ref"] * win // points.WB_HZ, 30, name + " ref")
        ratio = pll * point["q"]
        target = ref * point["p"]
        if abs(ratio - target) > target // 20 + 50:
            raise AssertionError("%s ratio pll=%d ref=%d" % (name, pll, ref))


@cocotb.test()
async def window_sweep(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    for win in (200, 1000, 4000):
        pll, _, _, _, _ = await measure(dut, win)
        near(pll, point["f_out"] * win // points.WB_HZ, max(8, win // 50), "win %d" % win)


@cocotb.test()
async def compare_window(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    await wb(dut, FMIN, write=True, data=9000)
    await wb(dut, FMAX, write=True, data=11000)
    await wb(dut, WIN, write=True, data=4000)
    await wb(dut, FM, write=True, data=0x5)
    await wait_status(dut, FM_DONE, cycles=12000)
    if not (await wb(dut, STATUS) & FREQ_OK):
        raise AssertionError("in-range compare")
    await wb(dut, FMAX, write=True, data=10)
    await wb(dut, STATUS, write=True, data=FM_DONE | FREQ_ERR)
    await wb(dut, FM, write=True, data=0x5)
    status = await wait_status(dut, FREQ_ERR, cycles=12000)
    if status & FREQ_OK:
        raise AssertionError("out-of-range still ok")


@cocotb.test()
async def continuous_mode(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    await wb(dut, WIN, write=True, data=400)
    await wb(dut, FM, write=True, data=0x3)
    await wait_status(dut, FM_DONE, cycles=4000)
    await wb(dut, STATUS, write=True, data=FM_DONE)
    if await wb(dut, STATUS) & FM_DONE:
        raise AssertionError("clear failed")
    await wait_status(dut, FM_DONE, cycles=4000)
    await wb(dut, FM, write=True, data=0x0)


@cocotb.test()
async def dead_channel(dut):
    await reset(dut)
    await hold(dut)
    await wb(dut, WIN, write=True, data=200)
    await wb(dut, FM, write=True, data=0x1)
    status = await wait_status(dut, FM_DONE, cycles=8000)
    dead = (status >> 8) & 0xF
    if (dead & 0x1) == 0 or (dead & 0x2) != 0:
        raise AssertionError("dead mask 0x%X" % dead)
    if await wb(dut, CPLL) != 0:
        raise AssertionError("dead pll count")


@cocotb.test()
async def clkout_divider(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    await ClockCycles(dut.wb_clk_i, 20)
    if _int(dut.clk_out.value) != 0:
        raise AssertionError("clk_out not held low")
    await wb(dut, CDIV, write=True, data=4)
    ctrl = await wb(dut, CTRL)
    await wb(dut, CTRL, write=True, data=ctrl | (1 << 8))
    await RisingEdge(dut.clk_out)
    t0 = get_sim_time(unit="ns")
    await FallingEdge(dut.clk_out)
    t1 = get_sim_time(unit="ns")
    await RisingEdge(dut.clk_out)
    t2 = get_sim_time(unit="ns")
    high = t1 - t0
    low = t2 - t1
    if abs(high - 50) > 15 or abs(low - 50) > 15:
        raise AssertionError("half periods %s %s" % (high, low))


@cocotb.test()
async def monitor_mux(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    ctrl = await wb(dut, CTRL)
    await wb(dut, CTRL, write=True, data=(ctrl & ~(7 << 12)) | (1 << 9) | (5 << 12))
    await ClockCycles(dut.wb_clk_i, 2)
    if _int(dut.mon.value) != _int(dut.ready.value):
        raise AssertionError("mon ready")
    await wb(dut, CTRL, write=True, data=(ctrl & ~(7 << 12)) | (1 << 9) | (0 << 12))
    await ClockCycles(dut.wb_clk_i, 4)
    if _int(dut.mon.value) != 1:
        raise AssertionError("mon lock")
    await wb(dut, CTRL, write=True, data=ctrl & ~(1 << 9))
    await ClockCycles(dut.wb_clk_i, 2)
    if _int(dut.mon.value) != 0:
        raise AssertionError("mon disabled")


@cocotb.test()
async def irq_and_clear(dut):
    await reset(dut)
    point = points.POINTS[0]
    await wb(dut, IRQ, write=True, data=LOST)
    await program(dut, 0, point["p"], point["q"])
    await release(dut)
    await wait_status(dut, READY)
    dut.u_pll.lock_out.value = Force(0)
    status = await wait_status(dut, LOST, cycles=4000)
    dut.u_pll.lock_out.value = Release()
    if _int(dut.user_irq.value) & 1 != 1 or status & READY:
        raise AssertionError("irq/ready after loss 0x%08X" % status)
    await wb(dut, IRQ, write=True, data=0)
    await ClockCycles(dut.wb_clk_i, 2)
    if _int(dut.user_irq.value) & 1:
        raise AssertionError("irq stayed after the mask cleared")
    await wb(dut, STATUS, write=True, data=LOST)
    if await wb(dut, STATUS) & LOST:
        raise AssertionError("sticky clear")


@cocotb.test()
async def ready_needs_frequency(dut):
    await reset(dut)
    point = points.POINTS[0]
    await program(dut, 0, point["p"], point["q"])
    ctrl = await wb(dut, CTRL)
    await wb(dut, CTRL, write=True, data=ctrl | (1 << 17))
    await release(dut)
    await wait_status(dut, LOCK_Q)
    if await wb(dut, STATUS) & READY:
        raise AssertionError("ready before a frequency check")
    await wb(dut, FMIN, write=True, data=9000)
    await wb(dut, FMAX, write=True, data=11000)
    await wb(dut, WIN, write=True, data=4000)
    await wb(dut, FM, write=True, data=0x5)
    await wait_status(dut, READY, cycles=12000)
