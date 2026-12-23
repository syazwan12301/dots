"""Writes everything drawn from marks.py: the sigils, the crests and the wordmark.

    python3 tools/icon/build.py"""
import json
import re
from pathlib import Path

from marks import CRESTS, SIGILS, wordmark

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "Dots/Assets.xcassets"
BONE, CORONA, EMBER, BRONZE = "#E9E4DA", "#FFE9C4", "#FF5A1F", "#A88455"
START = "// Written by tools/icon/build.py from tools/icon/marks.py. Change it there."
END = "// End of the written part."


def swift(file, lines):
    path = ROOT / "Dots/UI" / file
    text = path.read_text()
    before, rest = text.split(START)
    after = rest.split(END)[1]
    indent = before[before.rindex("\n") + 1:]
    path.write_text(before + START + "\n" + "".join(f"{indent}{line}\n" for line in lines) + indent + END + after)


def svg(name, parts, box):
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
    letters, rings, eyes, small, box = wordmark()
    svg("Logo", [
        (outline, color) for group, color in (
            (letters, BONE), (rings, CORONA), (eyes, EMBER), (small, BRONZE)) for outline in group], box)


if __name__ == "__main__":
    swift("SkillIcon.swift", [f'case .{name}:\n            "{o.data}"' for name, o in SIGILS.items()])
    swift("ForceMark.swift", [
        f'static let {name} = Path(outline: "{o.data}")' for name, o in CRESTS.items()])
    logos()
