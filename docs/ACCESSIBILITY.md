# Accessibility

The whole game is meant to be playable without seeing the board, without touching it precisely, and
without telling colors apart. The board is one Metal picture, so everything assistive technology knows about it
comes from `Dots/Render/BoardAccessibility.swift`: `BoardSpeech` puts a board into words (plain Swift, tested),
and `BoardAccessibility` gives iOS one element for each square.

## Playing the board

| With | How |
|---|---|
| **VoiceOver** | Every square and pit of the field is an element, at most 70. Drag a finger to explore, or swipe left and right along a row. Double-tap sends a fighter or uses the selected skill. Swipe up or down for actions. Three-finger swipes move up to five squares and stop at the edge |
| **Switch Control** | Only useful stops: the cursor, the last move, squares where someone can close a ring, or a selected skill's targets. At most 20. The rest is in the actions menu |
| **Voice Control** | "Show numbers", then "Tap 12", or by place: "Tap row 3, column 5" |

- **Places** count from the far edge and from the left, both from 1, and name the edge or corner a square lies on:
  "Empty, row 3, column 1, left edge". They never change during a battle, so a listener can keep a map in mind.
- A square says what is on it, where it is, and what could happen: "You can capture 1 fighter here, against the left edge", with the
  points if they aren't one a fighter, and "and win". The enemy's chances are said too, and where a fighter would be captured at once.
- **The fallen** are "fallen soldier", "your fallen soldier" after a lost battle, and "held by you". **The giant** says how many
  more fighters close the ring round him.
- **Actions**: use a ready skill here, describe surroundings, describe field, go to last move, and move in the directions the field allows.
- **Rotors**: My fighters, Enemy fighters, The fallen, Rings to close, Skill targets.
- **Announcements**: the field when a battle begins, then each move, skill, capture, freed fighter, score, new threat, "1 more point to win",
  oath at work, missed turn, undo and ending, with the reason if no square is left. They wait for
  VoiceOver to finish its sentence, but never for an animation: they come from the change of the board, at the tap. Only the board
  announces these, so the interface around it must not repeat them. The plate with a skill's name, its seal and the flying score are
  hidden from VoiceOver, so a skill's name is spoken once. Banners and gifts are on the result and the screens after it.
- **Words**: fighter, ring, square, edge, the fallen, banner, oath. Never stone, crossing, dot or loop. A test plays every field and listens.

## Settings

| Setting | Board | Interface |
|---|---|---|
| **Reduce Motion** | No push-in, shake, hold, orbit, breathing, inertia or debris. Of an effect only what lies still or fades stays. Ground that breaks out fades where it is, the camera cuts instead of diving, and the giant changes his pose without a movement | Fades only |
| **Increase Contrast** | Grid at 3:1 or more, half the fog, rims on captured fighters, wider marks, no grain or vignette | Ash `#B2B8BE`, bronze `#D1AB75`, ember `#FF7A45`; no faded text; 2 pt lines |
| **Differentiate Without Color** | Captured fighters carry a cut ring (Vigil) or a dot (Brood) | A mark, never only a tint, for whose turn it is and what is chosen |
| **Dim Flashing Lights** | All effects and their lights at 35%. No lightning below the Crown | Flares at 30 to 60%. The Frenzy edges rise evenly |
| **Reduce Transparency** | No change | Solid dark behind text |
| **Bold Text** | No change | Optima Bold |
| **Larger Text** | No change | Reading text grows and scrolls to the largest sizes. Big numbers are capped |

## Rules for color

- Small text needs 4.5:1, and large text, icons and lines that mean something need 3:1. On void: bone 15.8, corona 16.9, ember 6.4, ash 6.3, bronze 5.8.
- Text straight on the lit floor, with no dark falloff behind it: bone only.
- Deep ember is 2.2:1, so it never carries meaning by itself.
- The forces must be told apart by shape in greyscale: upright soldiers with a ring of light against low, horned beasts.

## Flashes and red

Flashing light can set off a seizure, for people who may not know they are at risk. So these hold with every setting off:

- At most three flashes in any second, over everything that runs at once. A flash is a rise and fall of a tenth of full brightness, over a
  quarter of the middle of what the eye sees (WCAG 2.3.1): 21,800 square points, or 3.6 squares when the board is closest.
- Ember never pulses. An ember layer rises once, then only falls, and so do the edges of the screen in Frenzy. A heartbeat is for
  sound and haptics; light that flickers is gold.
- A white core covers less than 2 squares, for a frame or two.

`EffectSafetyTests` reads every file in `Dots/Effects` and estimates the light of each effect, of each skill with the landings after
it, and of a ring with its souls and the win. The estimate is rather too high, as if everything were in one place. It does not
replace a look at the real screen with a flash analyzer, and it does not cover the interface.

## Known limits

- `FlashLimit` dims what would be the fourth flash in a second. It knows the effects of a match, but not yet the lightning below the Crown.
- Frenzy gives 2 seconds a move. That is too short for VoiceOver or Switch Control, and Trial 5 uses it, so it
  closes Trials 6 to 9 to those players. In the Night, Storm uses it too, but the other road never does. Not decided yet: 20 seconds a move while either is on.
- None of this has been tried on a device yet. The settings table says what each part must do.
- Words for the board are in English only, like the rest of the game.

## How to test

`BoardAccessibilityTests` covers the words, threats, order and limits. The rest needs a device, because the
simulator has no VoiceOver:

1. Turn on VoiceOver and Screen Curtain (three-finger triple tap). Play a Duel to 3 and win. Every step must be possible by ear.
2. In that match: explore by touch, use all five rotors, use a skill from the actions and one from its seal, walk to the edge and into a pit.
3. Switch Control with one switch: place a fighter, use a skill, open and close Pause.
4. Voice Control: "Show numbers", place a fighter, "Tap Pause".
5. Turn on each setting above, one at a time, during a match, and compare with the table.
6. Accessibility Inspector: run the audit on every screen, at the default and the largest text size.
7. View a screenshot in greyscale, 300 px wide. If anyone hesitates over whose fighter it is, change the shape.
8. Begin a Night with VoiceOver: choose a skill, a road, win a battle, take a gift, and lose one. After every step the focus has to land on the new page.
