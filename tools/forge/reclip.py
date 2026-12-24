#!/usr/bin/env python3
"""Makes a finished model's clips anew, in seconds. Mesh and textures stay as they are.

reclip.py brute lord-obrem              all of their clips
reclip.py brute --only roar,die         only these
reclip.py brute --only roar --strip roar out.png [--turn 40] [--tilt 80] [--at 0,.4,.8]    and draws it (see check.py)
reclip.py brute --only roar --out /tmp/brute.unit               somewhere else than Dots/Models
"""
import importlib
import inspect
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
VIGIL = {"shieldbearer", "halberdier", "veteran"}


def clips_of(name, only):
    """The skeleton and its actions. A `clips` function that takes `only` makes just those, and what they lean on."""
    import rig

    folder = os.path.join(HERE, "vigil" if name in VIGIL else "brood")
    if any(path in sys.path for path in (os.path.join(HERE, "vigil"), os.path.join(HERE, "brood")) if path != folder):
        sys.exit("soldiers and monsters one after the other, please: their folders have files of the same name")
    if folder not in sys.path:
        sys.path.insert(0, folder)
    if name in VIGIL:
        # Soldiers have solvers of their own: vigil/motion.py.
        soldier = importlib.import_module(name)
        body = soldier.rig()
        some = {"only": only} if "only" in inspect.signature(soldier.clips).parameters else {}
        frames = soldier.clips(body, **some)
        rig.reset()
        armature = body.armature(0.59)
        return armature, {n: body.action(armature, n, m, 0.59, loop) for n, (m, loop) in frames.items() if not only or n in only}
    import finish

    beast = importlib.import_module("lords").NAMED[name] if name.startswith("lord-") else importlib.import_module(name)
    rig.reset()
    armature, right, _ = beast.skeleton(rig)
    finish.adjust(armature, right)
    some = {"only": only} if "only" in inspect.signature(beast.clips).parameters else {}
    return armature, {n: a for n, a in beast.clips(rig, armature, **some).items() if not only or n in only}


def main():
    args, only, out, strip, turn, tilt, at = sys.argv[1:], None, None, None, "-28", "38", None
    for flag, count in (("--only", 1), ("--out", 1), ("--strip", 2), ("--turn", 1), ("--tilt", 1), ("--at", 1)):
        if flag in args:
            i = args.index(flag)
            value = args[i + 1:i + 1 + count]
            del args[i:i + 1 + count]
            only = set(value[0].split(",")) if flag == "--only" else only
            out = value[0] if flag == "--out" else out
            strip = value if flag == "--strip" else strip
            turn = value[0] if flag == "--turn" else turn
            tilt = value[0] if flag == "--tilt" else tilt
            at = value[0] if flag == "--at" else at
    import export

    made = []
    for name in args:
        source = os.path.join(HERE, "../../Dots/Models", name + ".unit")
        path = out or source
        armature, actions = clips_of(name, only)
        lost = (only or set()) - set(actions)
        if lost:
            sys.exit(f"{name} makes no {' '.join(sorted(lost))}")
        if path != source and not os.path.exists(path):
            shutil.copy(source, path)
        export.reclip(path, armature, actions)
        made.append(path)
    check = [sys.executable, os.path.join(HERE, "check.py"), *made, "--turn", turn, "--tilt", tilt]
    sys.exit(subprocess.run(check + (["--strip", *strip] if strip else []) + (["--at", at] if at else [])).returncode)


if __name__ == "__main__":
    main()
