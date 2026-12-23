# App Store

Copy describes the redesign: check it against the final build. Apple's pages were read on 23 December 2026.

## Text

| Field | English | Malay |
|---|---|---|
| Name (30) | **dots: Onyx and Ember** | same |
| Subtitle (30) | A duel on endless stone | Duel di atas batu tanpa tepi |
| Promotional text (170) | Two forces, one floor of black stone. Close a loop and everything inside it is yours. Nine Keepers are waiting, or ask someone to sit across from you. | Dua kuasa, satu lantai batu hitam. Tutup satu gelung dan semua di dalamnya milik anda. Sembilan Keeper menunggu, atau ajak seseorang duduk bertentangan. |
| Keywords (100 bytes) | strategy,board,abstract,two player,offline,territory,capture,tactics,logic,turn based,solo,loop | strategi,papan,dua pemain,luar talian,wilayah,tawan,taktik,logik,minda,giliran,solo,gelung |

Other names: **Onyx and Ember**, **Nine Keepers**. A search of the US and Malaysian stores found no game with these
two. Plain "dots" is a poor choice: "Two Dots", "Enclosure: Dots Strategy" and an app called "dots" are there already.
Only App Store Connect can confirm a name; trademarks are unchecked.

**Description, English**

> An eclipse and an ember fight over an endless floor of black stone.
>
> Take turns setting one stone on a crossing. When your stones close a loop around the enemy, everything inside changes
> hands: Onyx ground sinks into still water, Ember ground cracks over fire. The first to the agreed score wins.
>
> Trials: nine Keepers, each with a skill of their own, faced in order.\
> Duel: two people, one device.\
> Practice: the computer, at the strength you choose.\
> Skills: bring three of nine. Raise a wall, turn the ground, wake a captured stone.\
> Frenzy: two seconds a move, if you want it.
>
> No ads. No account. No connection needed. The game collects nothing about you.
>
> Needs iPhone 15 Pro or later, iPad with M1 or later, or iPad mini (A17 Pro).

**Description, Malay** (the game itself is in English, and the text says so)

> Gerhana dan bara berebut lantai batu hitam yang tiada penghujung.
>
> Letakkan sebiji batu di persilangan, bergilir-gilir. Apabila batu anda menutup gelung mengelilingi lawan, semua di
> dalamnya bertukar tangan: tanah Onyx tenggelam menjadi air yang tenang, tanah Ember merekah di atas api. Yang dahulu
> mencapai mata yang dipersetujui, menang.
>
> Trials: sembilan Keeper, masing-masing dengan kemahiran sendiri, dihadapi mengikut turutan.\
> Duel: dua orang, satu peranti.\
> Practice: lawan komputer, pada tahap pilihan anda.\
> Skills: bawa tiga daripada sembilan. Dirikan tembok, putar lantai, bangkitkan batu yang ditawan.\
> Frenzy: dua saat setiap giliran, jika anda mahu.
>
> Tiada iklan. Tiada akaun. Tidak perlu sambungan internet. Permainan ini tidak mengumpul apa-apa tentang anda.
>
> Permainan dalam bahasa Inggeris. Memerlukan iPhone 15 Pro atau lebih baharu, iPad dengan M1 atau lebih baharu, atau iPad mini (A17 Pro).

## Pictures

Six iPhone screenshots, straight from the game, 1320 × 2868. One line of Optima, nothing else.

| | Shot | Caption | Malay |
|---|---|---|---|
| 1 | Onyx closes a loop: still water, stones mirrored | Close the loop. Take what is inside. | Tutup gelung. Ambil isinya. |
| 2 | Mid-match from above, both scores showing | Two forces. No edge. | Dua kuasa. Tiada tepi. |
| 3 | Ember capture: cracked floor, score rising | Ground changes hands. | Tanah bertukar tangan. |
| 4 | Twist aimed at its 3×3 box | Bring three skills. Choose the moment. | Bawa tiga kemahiran. Pilih saatnya. |
| 5 | A Keeper (Dorrem) before the match | Nine Keepers, in order. | Sembilan Keeper, mengikut turutan. |
| 6 | The winning loop, still lit | The last loop stays lit. | Gelung terakhir terus menyala. |

An iPad 13-inch set is also required, and from April 2027 an iPhone Duo set (iOS 27.1 SDK or later).

**Preview, 26 seconds.** Screen recording only, 886 × 1920, 30 fps. It plays muted at first, hence the text. Cuts and fades only.

| Seconds | Picture | Text |
|---|---|---|
| 0–4 | One stone short of a loop. The stone lands, the loop closes | Close the loop. |
| 4–8 | Held: water, the score counts up (poster frame at second 5) | Take what is inside. |
| 8–13 | Ember answers in two moves; the floor cracks | Two forces. |
| 13–17 | Twist turns a box and opens a loop | Three skills each. |
| 17–21 | A Keeper, then the first stone in that Trial's light | Nine Keepers. |
| 21–26 | The winning loop, slow orbit, fade to the logo | dots |

## Age rating: expect 9+

| Question | Answer | Why |
|---|---|---|
| Guns or other weapons | Infrequent (9+) | A skill is called Bomb. It clears stones |
| Mature or suggestive themes | Infrequent (9+) | Only because of the name Suicide. "None" without it |
| Violence; horror or fear | None | Stones capture stones: no people, creatures or blood. The mood is dark, not frightening |
| Contests; gambling; loot boxes | None | No events, stakes or purchases. "Bounty" is only a score |
| Everything else (web, chat, ads…) | None or No | Not in the game |

**The skill called Suicide.** The name is the owner's choice and stays. The risks:

- No guideline names the word, but review is a judgement: it could be refused as objectionable content (1.1), or the theme
  called frequent, which means 16+.
- Store text and pictures must suit age 4 (2.3.8), so the word stays out of all of them, including shots of the skill
  list, a loadout or Maurn's Trial.
- For some players it is a painful word, and that can become the story told about the game.

Ready alternative: **Sacrifice**, a known term in board games. Only the title in `SkillIcon.swift` and the text in `AGENTS.md`
change; saved loadouts still work.

## Only the owner can do

1. Join the Apple Developer Program (an individual's legal name is shown as seller), sign in Xcode, upload to TestFlight.
2. Publish a support page with a real contact, and a privacy page. Apple wants the privacy link **in the app too** (5.1.1),
   so Settings needs it. Text to use: "dots collects no data. Settings and results stay on your device
   (and in your own backup) and go when you delete the app. There are no accounts, ads or analytics." App Privacy answer: Data Not Collected.
3. Confirm the licence for the music covers an app on sale and its preview video.
4. Set price, countries, EU trader status and the encryption answer (the game has none of its own).
5. Send review notes, with a phone number: "No account or connection. All nine skills can be tried in Practice; Trials open in
   order. The skill named Suicide removes one of the player's own captured stones. No person is shown or referred to."

## Supported devices

Use `iphone-performance-gaming-tier` **alone**. [Apple's list](https://developer.apple.com/support/required-device-capabilities/)
gives it iPhone 15 Pro and later (not iPhone 15 or 15 Plus), iPad with M1 or later, and iPad mini (A17 Pro).
`ipad-minimum-performance-m1` lists no iPhone, and a developer [reports](https://developer.apple.com/forums/thread/773898) that with both, an iPhone 16 Pro Max refuses to install.
It must be in the first release: updates [can only relax requirements](https://developer.apple.com/documentation/bundleresources/information-property-list/uirequireddevicecapabilities).

The store should then show "Requires iOS 18.0 or later and a device with the A17 Pro chip or later" and lists the devices, like
[a game already on sale](https://apps.apple.com/us/app/resident-evil-village/id6450980545). Elsewhere the download
[fails with an error](https://developer.apple.com/library/archive/qa/qa1910/_index.html) (old page, wording unchecked).
