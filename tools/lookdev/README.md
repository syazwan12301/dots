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
