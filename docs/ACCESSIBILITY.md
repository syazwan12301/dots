# Accessibility

The whole game is meant to be playable without seeing the board, without touching it precisely, and
without telling colors apart. The board is one Metal picture, so everything assistive technology knows about it
comes from `Dots/Render/BoardAccessibility.swift`: `BoardSpeech` puts a board into words (plain Swift, tested),
and `BoardAccessibility` gives iOS one element for each crossing.

## Playing the board

| With | How |
|---|---|
| **VoiceOver** | Every crossing on screen is an element, at most 300. Drag a finger to explore, or swipe left and right along a row. Double-tap places a stone or uses the selected skill. Swipe up or down for actions. Three-finger swipes move five crossings |
| **Switch Control** | Only useful stops: the cursor, the last move, crossings where someone can capture, or a selected skill's targets. At most 20. The rest is in the actions menu |
| **Voice Control** | "Show numbers", then "Tap 12", or by place: "Tap 2 right, 1 up" |

- A crossing says what is on it, where it is from the last move (or from the center, before the first move), and what could happen:
  "Empty, 2 right, 1 up. You can capture 1 stone here."
- **Actions**: use a ready skill here, describe surroundings, describe board, go to last move, and move in eight directions,
  also past the edge of the screen.
- **Rotors**: My stones, Enemy stones, Threats, Skill targets.
- **Announcements**: each move, skill, capture, freed stone, score, missed turn, undo and result. They wait for
  VoiceOver to finish its sentence. Only the board announces these, so the interface around it must not repeat them.

## Settings

| Setting | Board | Interface |
|---|---|---|
| **Reduce Motion** | No push-in, shake, orbit, breathing or inertia. Stones, captures and turns fade in place | Fades only |
| **Increase Contrast** | Grid at 3:1 or more, half the fog, rims on captured stones, wider marks, no grain or vignette | Ash `#B2B8BE`, bronze `#D1AB75`, ember `#FF7A45`; no faded text; 2 pt lines |
| **Differentiate Without Color** | Captured stones carry a cut ring (Onyx) or a dot (Ember) | A mark, never only a tint, for whose turn it is and what is chosen |
| **Dim Flashing Lights** | Flashes at 35%, with a slower rise | No flare on scores |
| **Reduce Transparency** | No change | Solid dark behind text |
| **Bold Text** | No change | Optima Bold |
| **Larger Text** | No change | Reading text grows and scrolls to the largest sizes. Big numbers are capped |

## Rules for color

- Small text needs 4.5:1, and large text, icons and lines that mean something need 3:1. On void: bone 15.8, corona 16.9, ember 6.4, ash 6.3, bronze 5.8.
- Text straight on the lit floor, with no dark falloff behind it: bone only.
- Deep ember is 2.2:1, so it never carries meaning by itself.
- The forces must be told apart by shape in greyscale: ring against core, still water against cracked ground.

## Known limits

- Frenzy gives 2 seconds a move. That is too short for VoiceOver or Switch Control, and Trial 5 uses it, so it
  closes Trials 6 to 9 to those players. Not decided yet: 20 seconds a move while either is on.
- None of this has been tried on a device yet. The settings table says what each part must do.
- Words for the board are in English only, like the rest of the game.

## How to test

`BoardAccessibilityTests` covers the words, threats, order and limits. The rest needs a device, because the
simulator has no VoiceOver:

1. Turn on VoiceOver and Screen Curtain (three-finger triple tap). Play Practice to 5 and win. Every step must be possible by ear.
2. In that match: explore by touch, use all four rotors, use a skill from the actions and one from its seal, move off screen and come back.
3. Switch Control with one switch: place a stone, use a skill, open and close Pause.
4. Voice Control: "Show numbers", place a stone, "Tap Pause".
5. Turn on each setting above, one at a time, during a match, and compare with the table.
6. Accessibility Inspector: run the audit on every screen, at the default and the largest text size.
7. View a screenshot in greyscale, 300 px wide. If anyone hesitates over whose stone it is, change the shape.
