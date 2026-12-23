"""Contact sheets of the sigils and the identity, as HTML to screenshot.

The sigils are read back from SkillIcon.swift, so the sheet shows what the app draws.

    python3 tools/icon/sheets.py <folder>"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "Dots/UI/SkillIcon.swift").read_text()
PATHS = dict(re.findall(r'case \.(\w+):\n\s+"(M [^"]+)"', SOURCE))
CREST = dict(re.findall(r'static let (\w+) = Path\(outline: "([^"]+)"', (ROOT / "Dots/UI/ForceMark.swift").read_text()))
TITLES = dict(re.findall(r'case \.(\w+): "([^"]+)"', SOURCE.split("var summary")[0]))
BRONZE, CORONA, EMBER, BONE, ASH = "#A88455", "#FFE9C4", "#FF5A1F", "#E9E4DA", "#8C9198"

# The same two inner shadows as SkillIcon, in a box 100 units wide.
CAST = """<svg width=0 height=0 style="position:absolute"><filter id=cast x="-5%" y="-5%" width="110%" height="110%"
 color-interpolation-filters="sRGB">
<feGaussianBlur in=SourceAlpha stdDeviation="1.5"/><feOffset dx="-2.5" dy="-3.5" result=a />
<feComposite in=SourceAlpha in2=a operator=out result=b /><feFlood flood-opacity=".4"/><feComposite in2=b operator=in result=shade />
<feOffset in=SourceAlpha dx="1.4" dy="2" result=c /><feComposite in=SourceAlpha in2=c operator=out result=d />
<feFlood flood-color="#fff" flood-opacity=".4"/><feComposite in2=d operator=in result=edge />
<feMerge><feMergeNode in=SourceGraphic /><feMergeNode in=shade /><feMergeNode in=edge /></feMerge></filter></svg>"""


def icon(name, size, color):
    return (f'<svg width={size} height={size} viewBox="0 0 100 100" style="overflow:visible">'
            f'<path filter="url(#cast)" d="{PATHS[name]}" fill="{color}"/></svg>')


def row(size, color, gap, labels=False):
    cells = "".join(
        f'<div style="width:{gap}px;text-align:center">{icon(n, size, color)}'
        + (f'<p>{TITLES[n]}</p>' if labels else "") + "</div>" for n in PATHS)
    return f'<div style="display:flex;align-items:center;margin:0 0 26px">{cells}</div>'


def crest(force, size, lit=True):
    """The same fills as ForceMark."""
    cast = 'filter="url(#cast)"' if size >= 20 else ""
    dim = 1 if lit else 0.42 if force == "vigil" else 0.5
    glow = CORONA + "73" if force == "vigil" else EMBER + "aa"
    blur = f"filter:drop-shadow(0 0 {size * 0.075}px {glow})" if lit else ""
    if force == "vigil":
        body = f'<g style="{blur}"><path {cast} d="{CREST["vigil"]}" fill="url(#steel)" opacity="{dim}"/></g>'
    else:
        body = (f'<path {cast} d="{CREST["brood"]}" fill="url(#hide)" opacity="{dim}"/>'
                f'<path d="{CREST["core"]}" fill="url(#fire)" opacity="{dim}" style="{blur}"/>')
    return f'<svg width={size} height={size} viewBox="0 0 100 100" style="overflow:visible">{body}</svg>'


PAINT = """<svg width=0 height=0 style="position:absolute"><defs><linearGradient id=steel x1=0 y1=0 x2=1 y2=1>
<stop stop-color="#fff7e6"/><stop offset=".5" stop-color="#FFE9C4"/><stop offset=1 stop-color="#ccb082"/></linearGradient>
<linearGradient id=hide x1=0 y1=0 x2=0 y2=1><stop stop-color="#FF5A1F"/><stop offset=".5" stop-color="#db3d12"/>
<stop offset=1 stop-color="#8E1B0A"/></linearGradient><radialGradient id=fire cy=".38"><stop stop-color="#ffedc2"/>
<stop offset=1 stop-color="#ffa852"/></radialGradient></defs></svg>"""


STYLE = f"""<meta charset=utf-8><style>body{{margin:0;padding:44px 40px;color:{ASH};font:14px Helvetica,Arial,sans-serif;
background:radial-gradient(circle at 30% 0%,#1d2025,#15171B 45%,#0c0e11)}}p{{margin:14px 0 0}}</style>"""


def sigils():
    rows = (row(96, BRONZE, 146, True) + row(60, BONE, 146) + row(44, CORONA, 146)
            + row(44, EMBER, 146) + row(28, CORONA, 146) + row(24, BONE, 146) + row(24, ASH, 146))
    grey = "".join(row(size, color, 146) for size, color in ((44, EMBER), (28, CORONA), (24, BRONZE)))
    black = "".join(row(size, "#000", 146) for size in (44, 24)).replace('filter="url(#cast)"', "")
    return (f'{STYLE}{CAST}{rows}<div style="filter:grayscale(1)">{grey}</div>'
            f'<div style="background:#c9ccd2;padding:20px 0 1px">{black}</div>')


def crests():
    rows = ""
    for lit in (True, False):
        cells = "".join(
            f'<div style="margin-right:{max(14, size * 0.3):.0f}px">{crest(force, size, lit)}</div>'
            for size in (120, 64, 44, 34, 24, 22, 16, 14) for force in ("vigil", "brood"))
        rows += f'<div style="display:flex;align-items:center;margin-bottom:30px">{cells}</div>'
    return f'{STYLE}{CAST}{PAINT}{rows}<div style="filter:grayscale(1)">{rows}</div>'


if __name__ == "__main__":
    Path(sys.argv[1], "sigils.html").write_text(sigils())
    Path(sys.argv[1], "crests.html").write_text(crests())
