"""The roar of something enormous, 2.8 s: it takes notice and sinks, fills itself with air and rears, and at 0.8 s the voice breaks out and
throws the whole body forward. It holds as long as the breath lasts, shaking, then sags, shuts its jaws and is still again.

Nothing moves together: the hips lead, then chest, neck and head, and the arms arrive last."""
import numpy as np

VOICE, SECONDS = .8, 2.8
LATE = {'chest': .02, 'neck': .05, 'head': .07, 'clavicle.L': .05, 'clavicle.R': .06, 'upper_arm.L': .06, 'upper_arm.R': .08, 'forearm.L': .11, 'forearm.R': .13, 'hand.L': .15, 'hand.R': .17, 'fingers.L': .18, 'fingers.R': .20}


def great(rig, arm, stance, feet, gather, rear, cry, turn, spent, open=30, shiver=1.0, idle=None, lasts=1.10, late=1.0, name='roar'):
    """Every pose is added to `stance`. `turn`: what the body does while the voice lasts, after `cry`."""
    names = set(stance).union(*map(set, (gather, rear, cry, turn, spent)))
    add = lambda *more: {**{n: tuple(sum(np.array(m.get(n, (0, 0, 0)), 'f8') for m in (stance, *more))) for n in names}, **feet}
    end = VOICE + lasts
    keys = [(0, add()), (.36, add(gather)), (.70, add(rear), 'heavy'), (.94, add(cry), 'burst'), (.94 + (end - .94) * .45, add(cry, {n: np.multiply(v, .55) for n, v in turn.items()})),
            (end, add(cry, turn)), (end + .34, add(spent)), (SECONDS, add())]
    # Ribs that heave: a great breath in, then the shudder of the voice, then two spent ones.
    def ribs(t):
        out = np.sin(np.pi * 2 * (t - end) / .62) * rig.swell(t, end + .05, SECONDS - .3, .15, .3)
        return {'chest': (-2.2 * out, 0, 0), 'clavicle.L': (0, -3 * out, 0), 'clavicle.R': (0, 3 * out, 0), 'move:hips': (0, 0, .004 * out)}
    limbs = {'spine': .4, 'chest': .8, 'clavicle.L': 1, 'clavicle.R': 1, 'upper_arm.L': 1.1, 'upper_arm.R': 1.1, 'forearm.L': 1.5, 'forearm.R': 1.5, 'fingers.L': 3, 'fingers.R': 3}
    layer = rig.layers(rig.voice(VOICE, end, open=open, head=1.5, chest=1.1, hertz=7.5), rig.tremble(VOICE, end, .8 * shiver, limbs, hertz=7), rig.tremble(.45, .72, .35 * shiver, limbs, hertz=6), ribs)
    delay = {n: d * late for n, d in LATE.items() if n in names}
    return rig.clip(arm, name, SECONDS, keys, layer=layer, delay=delay, begin=idle, end=idle, blend=.3)
