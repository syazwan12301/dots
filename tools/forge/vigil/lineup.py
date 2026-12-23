"""python3 lineup.py out.png: the three soldiers together, from the exported files: close, turned, and at the size they have in play."""
import sys
from show import show
MEN = ('shieldbearer', 'halberdier', 'veteran'); fill = .78 * 36 * 6 / 1.02; jobs = []
for n in MEN: jobs.append((n, 0, 'idle', 0, -24, 76, (400, 560), fill))
for n in MEN:
    for az in (25, 165): jobs.append((n, 0, 'idle', 0, az, 50, (200, 300), fill * .92))
for n in MEN:
    for clip, t, az in (('idle', 0, 25), ('idle', 0, 160), ('brace', .4, 25), ('strike', .3, 25)): jobs.append((n, 1, clip, t, az, 38, (100, 120), 90 / 120 * 36 * 6 / 1.02))
show(sys.argv[1], jobs)
