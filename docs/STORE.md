# App Store

Copy follows the army and monsters design: check it against the final build. Apple's pages were read on 23 December 2026.

## Text

| Field | English | Malay |
|---|---|---|
| Name (30) | **Vigil and Brood** | same |
| Subtitle (30) | The last army surrounds | Tentera terakhir mengepung |
| Promotional text (170) | Soldiers against monsters on an endless ruined field. Close a ring and every enemy inside turns to stone. Face nine Keepers, or sit down with someone and choose sides. | Askar menentang raksasa di medan runtuhan tanpa penghujung. Tutup kepungan, dan setiap musuh di dalamnya menjadi batu. Hadapi sembilan Keeper, atau main berdua. |
| Keywords (100 bytes) | strategy,board,tactics,war,fantasy,monsters,turn based,two player,offline,capture,territory,solo | strategi,papan,taktik,perang,fantasi,askar,raksasa,dua pemain,luar talian,wilayah,giliran,solo |

The working title **Ringfall** is risky: at least four games use the word, one of them a tactics game ("Ringfall: Void
Tactics"). "Ringfall: Vigil and Brood" fits but stays easy to confuse. Searches of the US and Malaysian stores found no
"Vigil and Brood". Only App Store Connect can confirm a name; trademarks are unchecked.

**Description, English**

> The last army on earth fights the way hunters do: it surrounds.
>
> Take turns sending one fighter onto the field. When yours close a ring round the enemy, everyone caught inside turns to
> stone and the ground is yours. The first to the agreed score wins.
>
> Trials: lead the Vigil against nine Keepers of the Brood, in order.\
> Duel: two people, one device.\
> Practice: the computer, at the strength you choose.\
> Skills: bring three of nine. Raise a wall, turn the ground, wake a captured fighter.\
> Frenzy: two seconds a move, if you want it.
>
> No ads. No account. No connection needed. The game collects nothing about you.
>
> Needs iPhone 15 Pro or later, iPad with M1 or later, or iPad mini (A17 Pro).

**Description, Malay** (the game itself is in English, and the text says so)

> Tentera terakhir di bumi bertempur seperti pemburu: mereka mengepung.
>
> Hantar seorang pejuang ke medan, bergilir-gilir. Apabila pejuang anda menutup kepungan, setiap musuh yang terperangkap
> menjadi batu dan tanah itu milik anda. Yang dahulu mencapai mata yang dipersetujui, menang.
>
> Trials: pimpin Vigil menentang sembilan Keeper daripada Brood, mengikut turutan.\
> Duel: dua orang, satu peranti.\
> Practice: lawan komputer, pada tahap pilihan anda.\
> Skills: bawa tiga daripada sembilan. Dirikan tembok, putar tanah, bangkitkan pejuang yang ditawan.\
> Frenzy: dua saat setiap giliran, jika anda mahu.
>
> Tiada iklan. Tiada akaun. Tidak perlu sambungan internet. Permainan ini tidak mengumpul apa-apa tentang anda.
>
> Permainan dalam bahasa Inggeris. Memerlukan iPhone 15 Pro atau lebih baharu, iPad dengan M1 atau lebih baharu, atau iPad mini (A17 Pro).

## Pictures

Six iPhone screenshots, straight from the game, 1320 × 2868. One line of Optima, nothing else. Pictures must suit age 4
(2.3.8): show rings, light and stone, never a blow landing on a person.

| | Shot | Caption | Malay |
|---|---|---|---|
| 1 | The Vigil closes a ring; monsters turn to stone | Close the ring. | Tutup kepungan. |
| 2 | Mid-match from above, both scores showing | Soldiers. Monsters. No edge. | Askar. Raksasa. Tiada tepi. |
| 3 | The Brood takes ground: it splits and burns | Ground changes hands. | Tanah bertukar tangan. |
| 4 | Twist aimed at its 3×3 box | Bring three skills. | Bawa tiga kemahiran. |
| 5 | A Keeper (Obrem) before the match | Nine Keepers, in order. | Sembilan Keeper, mengikut turutan. |
| 6 | The winning ring, still lit | The last ring holds. | Kepungan terakhir bertahan. |

An iPad 13-inch set is also required, and from April 2027 an iPhone Duo set (iOS 27.1 SDK or later).

**Preview, 26 seconds.** Screen recording only, 886 × 1920, 30 fps. It plays muted at first, hence the text. Cuts and fades only.

| Seconds | Picture | Text |
|---|---|---|
| 0–4 | One soldier short of a ring. He lands, the ring closes | Close the ring. |
| 4–8 | Held: monsters turn to stone, the score counts up (poster frame at second 5) | They turn to stone. |
| 8–13 | The Brood answers in two moves; the ground burns | Two forces. |
| 13–17 | Twist turns a box and opens a ring | Three skills each. |
| 17–21 | A Keeper, then the first soldier in that Trial's light | Nine Keepers. |
| 21–26 | The winning ring, slow orbit, fade to the title | (the name) |

## Age rating: expect 13+

| Question | Answer | Why |
|---|---|---|
| Cartoon or fantasy violence | Frequent (13+) | Soldiers fight monsters in every match. No blood; the fallen turn to stone |
| Guns or other weapons | Frequent (13+) | Swords, spears and halberds are always in view; a skill is called Bomb |
| Horror or fear | Infrequent (9+) | Monsters and a grim mood, no shocks. "Frequent" would also give 13+ |
| Mature or suggestive themes | Infrequent (9+) | Only because of the name Suicide. "None" without it |
| Realistic violence; everything else | None or No | Plainly fantasy. No gambling, purchases, web, chat or ads |

**The skill called Suicide.** The owner chose the name and it stays, but the risk is greater now that the fighters are people:

- No guideline names the word, but Apple could refuse it as objectionable (1.1) or call the theme frequent, which means 16+.
- The word stays out of store text and pictures, including shots of the skill list, a loadout or Maurn's Trial.
- For some players it is painful, and it can become the story told about the game. Never show a fighter harming himself.

Ready alternative: **Sacrifice**, a known term in board games. Only the title in `SkillIcon.swift` and the text in `AGENTS.md`
change; saved loadouts still work.

## Only the owner can do

1. Join the Apple Developer Program (an individual's legal name is shown as seller), sign in Xcode, upload to TestFlight.
2. Publish a support page with a real contact, and a privacy page, also linked **in the app** (5.1.1). Text: "The game
   collects no data. Your settings and match history are kept on your device, and in your own backup if you make one. Deleting the
   app removes them from the device. There are no accounts, ads or analytics." App Privacy answer: Data Not Collected.
3. Confirm the licence for the music covers an app on sale and its preview video.
4. Choose the name; set price, countries and EU trader status.
5. Send review notes, with a phone number: "No account or connection. All nine skills can be tried in Practice; Trials open in
   order. The skill named Suicide gives up one of the player's own captured fighters, already turned to stone, which
   crumbles. Nobody is shown harming themselves." Check that last line against the final animation.

## Supported devices

Use `iphone-performance-gaming-tier` **alone**. [Apple's list](https://developer.apple.com/support/required-device-capabilities/)
gives it iPhone 15 Pro and later (not iPhone 15 or 15 Plus), iPad with M1 or later, and iPad mini (A17 Pro).
`ipad-minimum-performance-m1` lists no iPhone, and a developer [reports](https://developer.apple.com/forums/thread/773898) that with both, an iPhone 16 Pro Max refuses to install.
It must be in the first release: updates [can only relax requirements](https://developer.apple.com/documentation/bundleresources/information-property-list/uirequireddevicecapabilities).

The store should then show "Requires iOS 18.0 or later and a device with the A17 Pro chip or later" and lists the devices, like
[a game already on sale](https://apps.apple.com/us/app/resident-evil-village/id6450980545). Elsewhere the download
[fails with an error](https://developer.apple.com/library/archive/qa/qa1910/_index.html) (old page, wording unchecked).
