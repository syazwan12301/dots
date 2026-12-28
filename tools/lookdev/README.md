# Lookdev

Draws the game's picture on any computer, without Xcode: the same shader (`Dots/Render/WorldCore.h`), models
(`Dots/Models/*.unit`) and textures (`assets/textures/*.png`) as the app, through WebGL 2 in headless Chromium. Needs Node and Playwright.

```sh
node tools/lookdev/render.mjs play out.png                          # states/play.json, 590 x 1278
node tools/lookdev/render.mjs play out.png --size 1179x2556         # phone size
node tools/lookdev/render.mjs play out.png --crop 100,900,1000,1000 # a part of the phone-size picture
node tools/lookdev/render.mjs play out.png --set quality=0 --set access=[1,0,0,0]
node tools/lookdev/render.mjs play out.png --assets folder          # stand-ins for models and textures not made yet
```

Effects from `Dots/Effects/`:

```sh
node tools/lookdev/render.mjs fx out.png --effect skill-bomb --moment 0.45        # one moment
node tools/lookdev/render.mjs fx out.png --effect skill-bomb --strip 12           # 12 moments in one picture, denser early
node tools/lookdev/render.mjs fx out.png --effect skill-bomb --strip 0.38,0.4,0.42 --columns 3
node tools/lookdev/render.mjs fx out.mp4 --effect skill-bomb --film 0,2.4,30      # from, to, frames a second; needs ffmpeg
node tools/lookdev/render.mjs fx out.png --effect skill-bomb --cost               # how often it paints the screen
```

`states/fx.json` is a corner of a match seen from close by; its `stage` says where an `--effect` plays. A strip shows the moments of the file, a film also its `hold`.
A picture of 420 x 560 takes about 2 s, so start with a strip. An unknown field, colour, cell or clip is an error that names the known ones.
For a whole event write a state of your own and keep it out of the repository:

```json
{
  "rows": ["o x ."], "origin": [0, 0], "camera": { "center": [1, 0], "distance": 7 },
  "effects": [{ "name": "skill-devour", "at": [1, 0], "aim": [0, 0], "start": 0, "scale": 1, "force": "vigil", "path": [[0, 0], [2, 1]] }],
  "units": { "0,0": { "clip": "cast", "start": 0 }, "1,0": { "clip": "die", "start": 0.4, "hold": true, "flash": { "keys": [[0.4, 0], [0.41, 2], [0.55, 0]] } } },
  "cells": { "1,0": { "presence": { "keys": [[0.4, 1], [1.1, 0]] } } }
}
```

- `effects`: `name`, `at` `[x, z, height]`, `aim`, `path`, `start` (seconds), `scale`, `force` (`vigil` or `brood`), `age` (for a still).
- Wherever a number belongs, `{"keys": [[seconds, value], …]}` lets it change with the effects' clock.
- `units` with `start` play their `clip` from then on, blended out of rest; `hold` keeps the last pose. `model` picks the figure. `flash` 0 to 1 flares, 1 to 2 turns it white-hot.
  Turning to stone: `stone` from 0 to 1 over 0.5 s. Waking: `flash` 0 to 1 over 0.25 s while `stone` is 1, then `stone` to 0 over 0.35 s.

A state is JSON. All fields are optional:

- `rows`, `origin`: the board as text. `o` Vigil, `x` Brood, `w` wall, `O` `X` with the Ghost skill, `q` `k` with a bounty, `.` empty.
  Captures are found by the page. Or `dots`, `walls` and `ground`, as the rules package prints a real match.
- `cells`: `{"column,row": {presence, captured, ghost, bounty, flash, mark}}`, over the values from `rows`.
- `units`: `{"column,row": {clip, at, stone, linked, turn, lift}}`: a clip, seconds into it, and so on.
- `camera`: `center`, `distance`, `tilt`, `yaw`, `tangent` (half the vertical field of view), `height`.
- `reveal`: `{from, age}`: every capture is spreading from there. `pulse`, `twist`, `turn`, `mood`, `mood2`, `sun`, `hero`, `access`: as in `docs/DESIGN.md`.
- `capture`: `[x, z, radius, seconds]` of the newest ring, which darkens the rest of the board (seconds below 0: none).
- `hero`: `[title scene 0 or 1, share of Trials beaten, map look 0 to 1, battle light 0 to 1.5]`. The map look is for a zoomed-out board. Without `hero` the battle light is 1.
- `pool`: `[x, z, half width, half height]` of the lit part of the field. Without it, the box around all fighters.
- `held` on a giant: `{clip, time, weight}`, a still pose mixed into its moving clip.
- `props`: `[{name, at: [x, z, y], turn, scale}]`; `scatter`: names to strew where joints meet; `giants`: fighters placed freely, also with `stone`, `ghost`, `bounty` and `presence` from 0 to 1.
- `time`, `quality` (0…2), `lod`, `reduceMotion`.

A place of the Trials (`states/span.json`, `states/lake.json`):

- `field`: `"span"`, `"lake"`, `"nave"`, `"crown"`, `"causeway"`, `"pyre"` or `"hill"`, with the plan, light and abyss read from the app's own
  `Field.swift`, `StageMood.swift` and `PlaceLook.swift`. `{"place", "rows", "origin"}` gives another plan: `.` is ground, a space none.
- With a field the camera fits all of it: `span` is where its far and near edge lie, from 1 at the top of the picture to -1,
  `margin` the squares left free at the sides, and `tell` prints how large the near and far rows come out in points.
- `rim`: `[near, far]` light of the turn on the lips. `matchPoint`, `lightning`: 0 to 1.
- `cells` also take `crack` (above 0 a fighter would be captured here, below 0 the ground is about to fall), `notch` and `refused`.
- `wishes`: `[[column, row, "e" | "s" | "se" | "sw", 1 to 2, below 0 for the Brood]]`: links the aimed fighter would make.
- `slabs`: `[{of: [column, row], at, fall, turn, tumble, scale, presence, place, light}]`: pieces of the ground on their way down, and the map's islands.
- `props` with `mirror` are drawn again upside down for still water. A giant that `lies` is under the ice.
