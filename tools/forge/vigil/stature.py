"""Proportions of a grown man in armour, about six and a half heads tall. Pieces are modelled on the plain body; this moves
them, and the joints inside them, to their final place: smaller helmets, broader shoulders, longer legs."""
import numpy as np
from kit import V, mix, smooth

HEAD, SHOULDERS, LEGS = .82, .020, 1.05
HIP_LINE = .90; LIFT = HIP_LINE * (LEGS - 1)  # everything above the hips rides on the longer legs

def rise(z): return np.where(z < HIP_LINE, z * LEGS, z + LIFT)

def trunk(P):
    x, y, z = np.moveaxis(np.asarray(P, float), -1, 0); wide = 1 + .06 * smooth(1.00, 1.30, z) * np.maximum(smooth(1.50, 1.42, z), smooth(.11, .18, np.abs(x)))
    return np.stack([x * wide, y, rise(z)], -1)

def head(P):
    x, y, z = np.moveaxis(np.asarray(P, float), -1, 0); k = mix(1, HEAD, smooth(1.38, 1.50, z)); c = -.035
    return np.stack([x * k, c + (y - c) * k, np.where(z < 1.48, z, 1.48 + (z - 1.48) * HEAD) + LIFT], -1)

def arm(P): return np.asarray(P, float) + V(SHOULDERS, 0, LIFT)

HEADS = ('helm', 'visor', 'pivot', 'bevor', 'aventail', 'hat', 'mask', 'hood', 'gorget')
ARMS = ('sleeve', 'pauldron', 'rerebrace', 'couter', 'elbow', 'vambrace', 'cuff', 'handback', 'palm', 'finger', 'thumb')

def apply(parts):
    for p in parts:
        if p.skin in ('weapon', 'shield') or p.name == 'rag': continue
        p.warp = head if p.name.startswith(HEADS) else arm if p.name.startswith(ARMS) else trunk
    return parts

def joint(name, P):
    """Where a joint ends up; the same maps as the pieces round it. Left side."""
    n = name.split('.')[0]
    if n in ('head', 'neck'): return head(P)
    return arm(P) if n in ('upper_arm', 'forearm', 'hand') else trunk(P)
