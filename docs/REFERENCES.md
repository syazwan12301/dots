# References, and what we do about them

Evidence turned into decisions. Read from search extracts and Mobbin previews in December 2026, not
from full articles. *Ours* marks a calculation or a judgement with no outside source.

## What gets rewarded

- **One strong idea, finished.** The 2026 [Design Awards](https://www.apple.com/newsroom/2026/06/apple-reveals-winners-of-the-2026-apple-design-awards/)
  give Visuals and Graphics for "beautiful imagery, skillfully drawn interfaces"; Cyberpunk 2077 won, praised for
  advanced use of Metal. Delight and Fun, which [Balatro won in 2025](https://developer.apple.com/design/awards/2025/),
  is for play made more satisfying by Apple technology. So we judge every screen on both: the picture, and
  what the phone does with it (120 fps, haptics, HDR), and finish the capture before anything else.
- **Every screen is a picture.** Monument Valley's team works to
  ["every screen is a piece of art"](https://www.itsnicethat.com/features/ustwo-games-monument-valley-3-illustration-digital-spotlight-111224).
  So any screen, paused at any time, must work as a poster: one subject, one light, empty space. If it needs its
  text to look designed, it fails.
- **Board pieces as the look.** Hitman GO [prototyped with real board pieces and kept them](https://www.gamedeveloper.com/design/for-square-enix-designing-i-hitman-i-as-a-board-game-just-made-sense).
  So fighters have weight, contact shadows and wear, and never squash, stretch or bounce.
- **Haptics make it feel alive.** A review of Balatro on phones credits
  [light taps on cards, buttons and draws](https://www.shacknews.com/article/141549/balatro-mobile-impressions) for its responsive
  feel. So sending a fighter always taps, and a capture taps once for each prisoner turning to stone, about 60 ms apart and at most six, then one heavy hit as the ground
  turns. Light, sound and tap share the same timestamps.
- **Beauty that hides the pieces is punished.** In Lumines Arise, themed levels
  [turn plain blocks into red and green apples](https://www.escapistmagazine.com/reviews/lumines-arise/) that one reviewer couldn't
  tell apart in any setting. So a Keeper's mood changes light, sky and air, but never a fighter's shape or colour; nothing behind the fighters may be brighter or faster than they are, and no effect hides a playable square
  for more than half a second.
- **Mark the last move.** Go players [expect it](https://bugs.kde.org/show_bug.cgi?id=343587), and
  [ask for a way to avoid misplaced stones](https://uk.boardgamearena.com/bug?id=64326) elsewhere. So the last fighter keeps a quiet
  mark until the next one lands, and pressing lights the square: lift to place, slide away to cancel.
- **Teach by playing.** Apple advises [a playable tutorial](https://developer.apple.com/design/human-interface-guidelines/designing-for-games),
  with written rules as something to look up. So a short first lesson has the player close a ring, with one line of text at a time. The
  rules stay in the menu and never appear unasked.

## Small figures on a phone

We found no source that measures figure size, and nothing useful on Mechabellum, Total War Battles or Diablo Immortal.

- **Clarity beats ideas.** Into the Breach's makers [drop a cool idea if it can't be shown clearly](https://gamedeveloper.com/design/-i-into-the-breach-i-dev-on-ui-design-sacrifice-cool-ideas-for-the-sake-of-clarity-every-time-).
  So a new look, prop or effect goes in only if both sides can still be counted in greyscale `late.png`.
- **Head and shoulders.** From above, [that is what players see](https://rocketbrush.com/blog/shape-language-in-game-character-design-how-to-make-characters-readable-and-consistent).
  So helmets, horns, backs and shoulders carry each fighter's look; detail on fronts and legs is wasted in play.
- **Light and dark right after outline.** Team Fortress 2 is praised for [clear value steps](https://medium.com/@xavierck/character-readability-in-team-fortress-2-and-overwatch-68c41d454465).
  So soldiers are pale at the top, monsters dark with a lit core, captured fighters mid-grey and matt, and the ground sits between.
- **If everything stands out, nothing does.** So the ground, props and free fighters' signs stay quieter than closed rings.
- **Detail turns to noise.** Players say Songs of Conquest's style [hurts the reading of figures](https://www.gamepressure.com/songs-of-conquest/can-the-pixel-art-style-be-turned-off/za1142b).
  So under about 34 pt a step (*ours*), foot signs become filled discs, and ground detail and stone fighters fade.

## Interface patterns (Mobbin, iOS)

Mobbin has few premium games, so these are cited for structure, and several as warnings.

| Screen | Reference | So we… |
|---|---|---|
| Title | [(Not Boring) Camera](https://mobbin.com/screens/a8707675-d7dd-418a-a97d-68b7c58627b1): a dim, real-looking scene, one title, one button. Its maker was a 2026 Design Award finalist with this app | fill the screen with the soldier and the giant, and give it the name and one main action. Duel, Practice and Skills are quiet text below. No tab bar |
| Trials | [WHOOP levels](https://mobbin.com/screens/6fe807ad-d87b-44ee-a924-3414682bd15a): engraved seals on near-black, but a wall of twelve identical padlocks | show one Keeper large, the other eight as seals. A locked Keeper is an unlit seal with its name readable, never a padlock |
| Trials | [Ahead](https://mobbin.com/screens/5bda2262-6340-4c2b-88ed-9bf108be1774), [Duolingo ABC](https://mobbin.com/screens/d016b202-6612-4df4-918a-b3088415b177): winding map, numbered bubbles, gifts | avoid the winding path entirely: it is the clearest sign of a children's app |
| Loadout | [happn](https://mobbin.com/screens/9c730f0f-8a95-4fcf-a04a-2410296a2c81): empty slots stay above the choices | keep three empty sockets at the top. Tapping a skill sets it in a socket; tapping the socket takes it out |
| Loadout | [CHOPT](https://mobbin.com/screens/d2af9ba5-6394-44ed-8053-178bd8953fd8): at the limit, the rest fade | dim the rest at three, but keep them readable; tapping one says "Remove a skill first" |
| Match | [Duolingo chess](https://mobbin.com/screens/0c9656e8-e6f0-4372-bf78-6e0cbe3e3c9d): the active side is the raised half; the change in score appears on the square where it happened | show "+3" in Optima on the captured ground, then let the score count up. Whose turn it is changes light *and* size |
| Match | [Apple Sports](https://mobbin.com/screens/e6815890-e221-47c0-9708-e00107140c5e): mirrored scores, clock between | mirror the scores, target between; digits are the largest text in a match |
| Result | [Blank Street](https://mobbin.com/screens/ac4dc09d-53ea-4de9-9a4b-f07f815a38d7): the finished game stays visible | leave the winning ring lit, large and orbiting. Winner, score, one bronze action; no card over it |
| Result | [Duolingo](https://mobbin.com/screens/cdc6c47f-f54a-4ac8-838f-cd25e99b2988), [Nibble](https://mobbin.com/screens/ff88b1db-0e3c-4d5a-acd8-1e2dd82ab89b): mascot, confetti, three stat tiles, exclamation mark | use none of these. "The Vigil wins", with no exclamation mark. A loss gets the same care as a win |

## Risks

- **Dark board outdoors.** Text over the dark falloff: bone has 14:1 contrast on basalt, ember 5.8:1, ash 5.7:1 and bronze 5.2:1. *Ours:* with
  10,000 lux on a 1,000-nit screen reflecting 4.5%, bone falls to about 6:1, but bronze, ash and ember to below 3:1.
  Studies find dark screens [lose little in bright rooms](https://pubmed.ncbi.nlm.nih.gov/28166901/), but we found none in sunlight.
  So scores, the status line and the clock are always bone, never ash or bronze. Increase Contrast lifts the
  ground's grid and the fighters' rims, and no state is shown by a dark tint alone.
- **The Brood can vanish.** *Ours:* in `play.png` a ravener's hide and the mud under it are almost equally bright. So every living monster
  has a jagged ember sign as large as the soldier's ring, and a rim light of at least 3:1 against the ground.
- **Colour-blindness.** Xbox guidance: [pair colour with shape, pattern or a label](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/103).
  So the test is a greyscale picture 300 px wide: smooth ring against broken ring, mended ground against cracked. If anyone hesitates, change the shape, not the hue.
- **Motion.** Apple warns about [needless motion, above all at the edges of the view](https://developer.apple.com/design/human-interface-guidelines/motion).
  So the tilt never changes during a turn, breathing moves a fighter by under 2 pt, the edges sink into mist, and the push-in on a capture stays short (8.5% now), never rotates
  and stops when touched. Reduce Motion removes all of it.
- **Heat and battery.** Apple says to cut work [as the thermal state rises](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum),
  and that [a steady rate beats a high one](https://developer.apple.com/library/archive/documentation/3DDrawing/Conceptual/MTLBestPracticesGuide/FrameRate.html).
  So use 120 fps only while something moves or is touched, and 60 while players think. At "fair", lower the resolution; at
  "serious", also drop reflections. Test 30 minutes of play on a real phone.
- **Age rating.** The skill named "Suicide" may need "Mature or Suggestive Themes" in
  [the questionnaire](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/), which gives 16+ if frequent, and may draw a reviewer's
  question. The owner chose the name knowingly: so answer honestly, and keep it out of screenshots and store text.
- **App Review.** Apple wants an app to be [more than a repackaged website](https://developer.apple.com/app-store/review/guidelines/), and screenshots that show
  the real experience. So store pictures are real frames of a match, never lookdev renders the phone can't reach.

## Name

"Ringfall" is taken: Steam lists [a tower defense game](https://store.steampowered.com/app/5516180/) and [a shooter](https://store.steampowered.com/app/1359380).
A web search found no game called "Vigil and Brood", though many are called [Vigil](https://store.steampowered.com/app/720560), and
[Vigil Games](https://trademark.justia.com/870/64/vigil-87064564.html) is a registered trademark. So always use the full name, and have the trademark registers searched properly before release.

## Not verified

We found no usable sources on Gris's interface, on Chants of Sennaar's readability, or on SmartGo. Neither Gris nor Monument Valley 3
is cited here as an award winner. The colour, contrast and frame limits marked *ours*, and all pixel and timing limits, are starting points to
test on a device.
