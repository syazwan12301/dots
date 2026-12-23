"""Writes everything drawn from marks.py: the sigils in SkillIcon.swift and the SVG logos.

    python3 tools/icon/build.py"""
import json
import re
from pathlib import Path

from marks import SIGILS, wordmark

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "Dots/Assets.xcassets"
BONE, CORONA = "#E9E4DA", "#FFE9C4"
START = "        // Written by tools/icon/build.py from tools/icon/marks.py. Change it there.\n"
END = "        // End of the written part.\n"


def swift():
    path = ROOT / "Dots/UI/SkillIcon.swift"
    cases = "".join(
        f'        case .{name}:\n            "{outline.data}"\n' for name, outline in SIGILS.items())
    text = path.read_text()
    before, rest = text.split(START)
    after = rest.split(END)[1]
    path.write_text(before + START + cases + END + after)


def svg(name, parts, box, corner=""):
    x0, y0, x1, y1 = box
    paths = "".join(f'<path d="{outline.data}" fill="{fill}"/>' for outline, fill in parts)
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    file = re.sub(r"(?<!^)(?=[A-Z])", "-", name).lower() + ".svg"
    (folder / file).write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{x1 - x0:g}" height="{y1 - y0:g}" '
        f'viewBox="{x0:g} {y0:g} {x1 - x0:g} {y1 - y0:g}">{paths}</svg>\n')
    (folder / "Contents.json").write_text(json.dumps({
        "images": [{"filename": file, "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True}}, indent=2) + "\n")


def logos():
    letters, ring, box = wordmark()
    svg("Logo", [(outline, BONE) for outline in letters] + [(ring, CORONA)], box)


if __name__ == "__main__":
    swift()
    logos()
