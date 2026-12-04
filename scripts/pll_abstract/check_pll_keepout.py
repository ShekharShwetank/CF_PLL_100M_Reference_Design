#!/usr/bin/env python3
"""Fail if wrapper signal metal lands on the CF_PLL_100M core.

The keepout is the core box, inset 15 um from the wrap origin, on li1,
met1, met2, and met3. The met1 corridor from the west edge to vpwr_int is
allowed. met4 and met5 are the power straps and are not counted.

Run after the wrapper harden:

    klayout -b -r scripts/pll_abstract/check_pll_keepout.py -rd gds=gds/user_project_wrapper.gds
"""

from __future__ import annotations

import sys
from pathlib import Path

try:
    import pya
except ImportError:
    sys.stderr.write("Run this with klayout -b -r check_pll_keepout.py -rd gds=...\n")
    raise SystemExit(2)

GDS_LAYER = {"li1": 67, "met1": 68, "met2": 69, "met3": 70}
METAL_DATATYPES = {16, 20}
CORE = (15.0, 15.0, 438.405, 369.06)
CORRIDOR = (0.0, 119.60, 59.20, 121.70)


def rd_value(name: str) -> str | None:
    value = globals().get(name)
    if isinstance(value, str) and value:
        return value
    for arg in sys.argv[1:]:
        if arg.startswith(name + "="):
            return arg.split("=", 1)[1]
    return None


def um(layout: pya.Layout, value: float) -> int:
    return int(round(value / layout.dbu))


def main() -> int:
    gds = rd_value("gds")
    if not gds:
        sys.stderr.write("pass -rd gds=gds/user_project_wrapper.gds\n")
        return 2
    path = Path(gds)
    if not path.is_file():
        sys.stderr.write(f"missing {path}\n")
        return 2
    layout = pya.Layout()
    layout.read(str(path))
    top = layout.top_cell()
    hits = []
    for inst in top.each_inst():
        if inst.cell.name.replace("GS_", "").replace("OY_", "") not in (
            "CF_PLL_100M",
        ) and "CF_PLL_100M" not in inst.cell.name:
            continue
        if inst.cell.name.endswith("_core"):
            continue
        origin = inst.trans.disp
        ox = origin.x
        oy = origin.y
        box = pya.Box(
            ox + um(layout, CORE[0]),
            oy + um(layout, CORE[1]),
            ox + um(layout, CORE[2]),
            oy + um(layout, CORE[3]),
        )
        corridor = pya.Box(
            ox + um(layout, CORRIDOR[0]),
            oy + um(layout, CORRIDOR[1]),
            ox + um(layout, CORRIDOR[2]),
            oy + um(layout, CORRIDOR[3]),
        )
        for layer_name, layer_no in GDS_LAYER.items():
            region = pya.Region()
            for dtype in METAL_DATATYPES:
                index = layout.find_layer(layer_no, dtype)
                if index < 0:
                    continue
                region |= pya.Region(top.begin_shapes_rec(index)) & pya.Region(box)
            # Drop shapes that belong to the PLL cell itself.
            for dtype in METAL_DATATYPES:
                index = layout.find_layer(layer_no, dtype)
                if index < 0:
                    continue
                region -= pya.Region(inst.cell.begin_shapes_rec(index)).transformed(inst.trans)
            if layer_name == "met1":
                region -= pya.Region(corridor)
            if region.is_empty():
                continue
            hits.append(f"{layer_name} {region.area()} dbu^2 at {inst.cell.name}")
    if hits:
        sys.stderr.write("keepout intrusions:\n")
        for hit in hits:
            sys.stderr.write(f"  {hit}\n")
        return 1
    print("keepout 0")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
