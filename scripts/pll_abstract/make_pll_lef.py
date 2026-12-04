#!/usr/bin/env python3
"""Project-local CF_PLL_100M LEF.

The catalog wrap LEF leaves the analog core open on met1, met2, and met3.
This copy blocks that interior and opens one met1 corridor from the west
edge to vpwr_int. The core GDS does not have that corridor: met2 and met3
obstruction cover the pin. The corridor exists so place-and-route has a
pin to land on. docs/ip_issues.md is the record of that gap.
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "ip" / "CF_PLL_100M" / "layout" / "lef" / "CF_PLL_100M.lef"
DST = ROOT / "openlane" / "user_project_wrapper" / "CF_PLL_100M_keepout.lef"

# vpwr_int is RECT 56.745 119.975 58.7 121.305. The corridor is a little
# taller than the pin and runs from the west edge through it.
CORRIDOR = (0.0, 119.60, 59.20, 121.70)
CORE = (15.0, 15.0, 438.405, 369.06)


def split_west_halo(text: str) -> str:
    old = "      RECT 0 0 15 184.11 ;"
    new = (
        "      RECT 0 0 15 119.60 ;\n"
        "      RECT 0 121.70 15 184.11 ;"
    )
    if old not in text:
        raise SystemExit("catalog LEF no longer has the west met1 halo rect")
    return text.replace(old, new, 1)


def extra_obs() -> str:
    x0, y0, x1, y1 = CORE
    cx0, cy0, cx1, cy1 = CORRIDOR
    # met1 core obstruction with the corridor cut out. Four rectangles
    # around the corridor, clipped to the core.
    met1 = [
        (x0, y0, x1, cy0),
        (x0, cy1, x1, y1),
        (max(x0, cx1), cy0, x1, cy1),
    ]
    lines = ["    LAYER met1 ;"]
    for rect in met1:
        lines.append(
            "      RECT %.3f %.3f %.3f %.3f ;" % rect
        )
    lines.append("    LAYER met2 ;")
    lines.append("      RECT %.3f %.3f %.3f %.3f ;" % CORE)
    lines.append("    LAYER met3 ;")
    lines.append("      RECT %.3f %.3f %.3f %.3f ;" % CORE)
    return "\n".join(lines) + "\n"


def main() -> None:
    text = split_west_halo(SRC.read_text())
    marker = "  END\nEND CF_PLL_100M"
    if marker not in text:
        raise SystemExit("could not find the end of the OBS block")
    text = text.replace(marker, extra_obs() + marker, 1)
    DST.write_text(text)
    print(f"wrote {DST}")


if __name__ == "__main__":
    main()
