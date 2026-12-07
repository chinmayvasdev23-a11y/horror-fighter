#!/usr/bin/env python3
"""Combines capture screenshots into one labelled sheet per scenario.

    python3 tools/ci/contact_sheet.py [shots_dir] [sheets_dir]

Shots are named <scenario>_<nn>_<label>.png (tools/ci/capture.gd). Each sheet
shows up to 16 shots, 4 per row, so a reviewer looks at one image per
scenario instead of dozens. A bot fight (fight_<boss>, S3.16) saves a frame
every half second and at key moments (labels ev_<kind>_...): its sheet has up
to 32 tiles, keeps every key-moment frame, and fills the rest with timed
frames spread evenly over the fight.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SHOTS = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "tests/output/shots"
SHEETS = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "tests/output/sheets"
TILE_W, TILE_H, PER_ROW, MAX_TILES = 480, 270, 4, 16
FIGHT_PREFIX, FIGHT_MAX_TILES, EVENT_LABEL = "fight_", 32, "ev_"
NAME = re.compile(r"^(?P<scenario>.+?)_(?P<n>\d{2,})_(?P<label>.+)\.png$")


def pick(scenario, shots):
    """The shots a sheet shows, in order."""
    shots = sorted(shots)
    if not scenario.startswith(FIGHT_PREFIX):
        return shots[:MAX_TILES]
    events = [s for s in shots if s[1].startswith(EVENT_LABEL)]
    timed = [s for s in shots if not s[1].startswith(EVENT_LABEL)]
    events = events[:FIGHT_MAX_TILES // 2]
    room = FIGHT_MAX_TILES - len(events)
    if len(timed) > room:
        step = len(timed) / room
        timed = [timed[int(i * step)] for i in range(room)]
    return sorted(events + timed)


def main() -> int:
    groups = defaultdict(list)
    for path in sorted(SHOTS.glob("*.png")):
        m = NAME.match(path.name)
        if m:
            groups[m["scenario"]].append((int(m["n"]), m["label"], path))
    SHEETS.mkdir(parents=True, exist_ok=True)
    for scenario, shots in sorted(groups.items()):
        shots = pick(scenario, shots)
        rows = (len(shots) + PER_ROW - 1) // PER_ROW
        sheet = Image.new("RGB", (TILE_W * PER_ROW, TILE_H * rows), (0, 0, 0))
        draw = ImageDraw.Draw(sheet)
        for i, (n, label, path) in enumerate(shots):
            x, y = (i % PER_ROW) * TILE_W, (i // PER_ROW) * TILE_H
            sheet.paste(Image.open(path).convert("RGB").resize((TILE_W, TILE_H)), (x, y))
            draw.rectangle((x, y + TILE_H - 18, x + TILE_W, y + TILE_H), fill=(0, 0, 0))
            draw.text((x + 6, y + TILE_H - 16), f"{n:02d} {label}", fill=(255, 230, 120))
        out = SHEETS / f"{scenario}.png"
        sheet.save(out)
        print(f"contact_sheet: {out.relative_to(ROOT) if out.is_relative_to(ROOT) else out} ({len(shots)} shots)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
