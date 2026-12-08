# Quiz Island — Android Port Guide

The complete specification of the iOS app **Quiz Island: Adventure & Fun**
(internal name *QuizSpark*), written so the Android version can be built to
behave and look the same without reading the Swift source.

Everything here was taken from the iOS code at version **1.0.1 (build 5)**.
Every number, colour and string was read from source; every count was
checked by script.

---

## 0. What is in this folder

| File | What it is |
|---|---|
| `ANDROID_PORT_GUIDE.md` | This document: screens, rules, design, data, store setup |
| `data/questions.json` | **All 1,000 island questions**, by island and level, with the island colours and image names |
| `data/pro_questions.json` | The 90 Pro-mode questions (30 easy, 30 medium, 30 hard) |
| `data/hints.json` | 1,000 written clues for Hint 1, keyed by the exact question text |
| `data/stickers.json` | All 167 stickers in 10 collections: id, image, price, description |
| `data/achievements.json` | All 64 awards: per-island ladders, grand cups, badges, the ultimate trophy |
| `data/game_rules.json` | Every rule as data: stars, gems, hints, unlocks, modes, Daily Challenge, sticker book, resume, audio |
| `data/assets.json` | Every image: size, transparency, where it is used, and its Android resource name |
| `export_assets.py` | Copies all artwork and sounds into an Android project with valid Android names |

Load the JSON files as app data (from `assets/`) rather than retyping
anything. The question text, the hint clues and the sticker ids must match
the iOS app exactly — the clues are looked up by question text, and sticker
ids are what a player's book is saved under.

```
python3 docs/android/export_assets.py  <your-android-project>/app/src/main
```

copies 242 images to `res/drawable-nodpi/`, 5 sounds to `res/raw/`, and
the app icon to `ic_launcher_source.png` (feed that to Android Studio's
*Image Asset* wizard to make the adaptive icon).

---

## 1. The app in one page

**What it is.** A family quiz game. Ten themed islands on an adventure map,
each with a winding trail of ten levels, each level ten questions with four
answers. 1,000 questions in all.

**Who it is for.** "Ages 7+" means seven *and up*. Children and adults play
it, often together. The art is bright and the tone is warm, but the
questions climb: level 1 suits a seven-year-old, level 10 is genuinely hard
for a well-read adult. The wording stays simple at every level.

**What a player does.**
1. Picks an island on the map, then a level on its trail.
2. Answers ten questions. After each, a "Did you know?" fact explains
   something about the answer.
3. Earns 0–3 stars and gems. One star clears the level and opens the next.
4. Spends gems on hints, and on stickers for a 25-page sticker book.
5. Wins awards in the Trophy Room.
6. Plays a free Daily Challenge, and (with Pro) five harder challenge modes.

**Business model.** Free download. All 10 islands and all 1,000 questions
are free forever. A **Pro** subscription (monthly or yearly) unlocks five
challenge modes, the full sticker shop and sticker-book pages 6–25.
No ads. No accounts. No data collected. Works fully offline.

**Store listing (iOS).** Name "Quiz Island: Adventure & Fun"; subtitle
"Family trivia, 1,000 questions"; category Games → Trivia (+ Family),
secondary Education. Age rating 4+. Support
`https://regina3579.github.io/quizisland-support/`, privacy
`https://regina3579.github.io/quizisland-support/privacy.html`.

---

## 2. Platform decisions to copy

| Topic | iOS today | Android equivalent |
|---|---|---|
| Orientation | Portrait only | `android:screenOrientation="portrait"` |
| Devices | iPhone only (iPad runs it in phone mode) | Phones. On tablets, letterbox to a phone shape (see §4.3) |
| Network | None, except the App Store for purchases | Only Google Play Billing |
| Accounts | None | None |
| Storage | All on device (UserDefaults) | DataStore / SharedPreferences (see §9) |
| Dark mode | Forced light | Force light (`Theme.Light`, ignore system dark) |
| Text size | Fixed sizes; system text size is not followed | See §4.2 — text laid over artwork must not scale with the font-size setting |
| Language | English only | English only |
| Display name under icon | "Quiz Island" | `android:label="Quiz Island"` |

Recommended stack: **Kotlin + Jetpack Compose**, single activity,
Navigation-Compose, DataStore, `kotlinx.serialization` for the JSON, Google
Play Billing Library, `SoundPool` for effects and `ExoPlayer`/`MediaPlayer`
for looping music. Minimum SDK 26 is comfortable.

---

## 3. Screen map

```
Launch
 └─ (first launch) Name Entry ─────────────────────────────┐
Adventure Map (home)  ◄──────────────────────────────────────┘
 ├─ Island Trail (10 levels)
 │    ├─ Locked-level card (popup)
 │    └─ Quiz (one level)
 │         ├─ Hint card / 50-50 card (popup)
 │         ├─ "Did you know?" full card (popup)
 │         ├─ "Not enough Gems yet" (alert)
 │         └─ Result
 │              ├─ Celebration (popup: Adventure Complete / Perfect Level)
 │              └─ Reward chest (inline)
 ├─ Locked Champion's Summit card (popup)
 ├─ Daily Challenge card ──► Pro Round (Daily) ──► Pro Result
 ├─ PRO crown ──► (no Pro) Pro Unlock page ──► Plans
 │            └► (Pro)    Pro Hub
 │                          └─ Briefing (per mode) ──► Pro Round ──► Pro Result
 │                                (Category Master: pick island on briefing)
 ├─ Timed Challenge icon ──► (no Pro) Pro Unlock page / (Pro) Briefing
 ├─ Sticker Book (full screen)
 │    ├─ Tips card (first time automatically)
 │    ├─ Page gate (locked page popup) ──► Pro Unlock page
 │    └─ Sticker Shop (sheet) ──► collection ──► buy / place
 ├─ Trophy Room (full screen)
 │    └─ Island ladder (sheet)
 ├─ Name chip ──► Name Entry (edit)
 └─ Settings button ──► Sound settings (sheet)
```

**Back button (Android).** Map: leave app. Trail: back to map. Quiz: same as
the ✕ — leave, keeping the saved place (no confirmation on map levels).
Pro round: show the Leave Challenge dialog. Popups and sheets: close them.
Result screens: same as "Back to Trail" / "Back to Pro".

---

## 4. Design system

### 4.1 The core idea: painted art + live text at fractions

Most screens are **one large painted picture** with only the changing parts
drawn on top: numbers, names, prices, counts. Every live element is placed
as a **fraction of the picture's width and height**, measured from the
artwork. The picture is shown whole (never cropped) at the screen's width,
so the fractions land in the same painted spot on any device.

Implement one helper and use it everywhere:

```kotlin
// rect = (x, y, width, height) as fractions of the picture (0..1)
fun Modifier.placed(rect: FracRect, picW: Dp, picH: Dp) =
    this.offset(x = picW * rect.x, y = picH * rect.y)
        .size(width = picW * rect.w, height = picH * rect.h)
```

Draw the picture with `ContentScale.Fit` inside a `Box` whose size is
`width × width / aspect`, then put the live pieces in the same `Box`.
Where a whole screen is one picture taller than the phone, put it in a
vertical scroll.

Text on the art often has an **outline** (iOS draws the string 8 times,
offset in 8 directions, in the outline colour, then the real text on top).
In Compose, draw a `Text` with `drawStyle = Stroke(width)` underneath a
normal `Text`.

**Rules that keep it right:**
- If a picture is replaced, its fractions must be re-measured.
- Wording baked into a picture cannot change without repainting it:
  the Leave Challenge dialog, the hint card's frame, the five briefing
  screens' titles and the Pro hub's card titles are painted.
- Transparent margins inside a picture shift what you *see*; measure from
  the visible (opaque) bounds, not the canvas.

### 4.2 Typography

iOS uses **SF Pro Rounded** (Apple-only). Use a rounded Google font with
the same feel — **Nunito** is the closest match (Fredoka is rounder,
Baloo 2 is chunkier).

| iOS style | Weight | Nunito |
|---|---|---|
| `Theme.display(size)` | Heavy | 900 Black (or 800) |
| `Theme.bold(size)` | Bold | 700 |
| `Theme.medium(size)` | Semibold | 600 |
| Results/hub big lettering | Black | 900 |

Sizes in this guide are iOS points; use the same number in `dp`. Many sizes
are given as a fraction of screen width (e.g. `w * 0.052`), which scales
with the device.

**Important:** text that sits inside painted artwork must not grow with the
user's font-size setting, or it overflows the art. Convert dp to sp without
the font scale (`with(LocalDensity.current) { 18.dp.toSp() }` uses the
density only), and use auto-shrink (`maxLines` + step down) where iOS uses
`minimumScaleFactor` (it shrinks text down to 45–70 % before truncating).

### 4.3 Colours

**Core tokens**

| Token | Hex | Use |
|---|---|---|
| ink | `#342E6C` | Main text on light surfaces |
| inkSoft | `#7A74A6` | Secondary text |
| correct | `#4CD964` | Right-answer tick and halo |
| incorrect | `#FF6B6B` | Wrong-answer cross, timer under 25 %, one-life banner |
| star / progress | `#FFD84D` | Stars, progress bar fill, hint chip borders |
| sunshine | `#FFC74C` | Timer between 25 % and 50 % |
| didYouKnow | `#FFF8D6` | Cream cards: fact strip, hint buttons, clue |
| gemPink | `#FF459E` | Gem prices |
| nextButton | `#8B5CF6 → #A855F7` (left→right) | Next / See My Stars / Add Stickers / Name "Let's Go!" |
| homeBackground | `#B8DBFF → #E0D4FF → #FFDBEB` (top→bottom) | Name entry, settings |

**Result screens and big lettering**

| Token | Hex |
|---|---|
| gold | `#FFD14C` |
| goldDeep | `#DE8F17` |
| goldPale | `#FFF2B8` |
| plum | `#471F75` |
| plumDeep | `#29124F` (outline of big white lettering) |
| night | `#121745` |
| Glossy pill pink | `#FF6BD9 → #EB269E` (Play Again, Awesome!) |
| Glossy pill blue | `#3D70F5 → #1F33B8` (Back to Trail / Back to Pro) |
| Glossy pill calm | `#735CB8 → #422E85` (Daily "Come back tomorrow") |
| Result tick | `#75E86B → #21AD3D` |
| Result cross | `#FF7A82 → #DB2945` |

**Screen-specific**

| Where | Hex |
|---|---|
| Map letterbox bars | `#032A25` |
| Map ink (names, settings icon) | `#4C2B0D` |
| Map island name label | `#47260A` |
| Map gem-number capsule | `#4A1A06` (blurred 2 dp) |
| Map name chip | `#FDFAF4` |
| Map settings button | fill `#FCF0CC`, ring `#997038` |
| Map Trophy count badge | `#D93D6B` |
| Pro hub letterbox | `#092625` |
| Pro fallback background | `#191467 → #2E1A79 (30–72 %) → #02212A` |
| Trophy Room wall | `#5D3E31` |
| Sticker book background | `#9EC7FF → #DBCCFF → #FFD9F2` |
| Sticker book cover | `#FF70B8 → #9E5CF5` (diagonal) |
| Sticker book pink buttons | `#FF75B8 → #FF4C94` |
| Sticker book page tints (cycle by page) | `#FFFAEB`, `#F0FCF2`, `#F2F5FF`, `#FFF2F7`, `#FAF7FF` |
| Crown-lock gold | `#FFD94C → #F79E17` |
| Shop PRO tag | `#ED8C29` |

**Island colours** (gradient top-left → bottom-right; also in `questions.json`)

| # | Island | Emoji | Start | End |
|---|---|---|---|---|
| 1 | Jungle Kingdom | 🦁 | `#5CCC70` | `#29995C` |
| 2 | Galaxy Quest | 🚀 | `#705CF2` | `#B857E6` |
| 3 | Dino Valley | 🦕 | `#85C74C` | `#479942` |
| 4 | Ocean Paradise | 🐬 | `#3DBDEB` | `#297AD9` |
| 5 | Explorer's Trail | 🧭 | `#FAA847` | `#F0704C` |
| 6 | Blossom Garden | 🌺 | `#FA85B8` | `#D15CB2` |
| 7 | Science Lab | 🔬 | `#4CB8FA` | `#5275F0` |
| 8 | Brain Castle | 🧩 | `#A86BFA` | `#EB66C7` |
| 9 | Ancient Kingdom | 👑 | `#DBA84C` | `#B27038` |
| 10 | Champion's Summit | 🏆 | `#FFB83D` | `#FF755C` |

Mode colours are in `game_rules.json` → `modes[].palette`.

### 4.4 Shared components

- **Press effect** on every button: scale to 0.96 while pressed, spring back.
- **Bubble card**: rounded rectangle (corner 26 unless stated), fill,
  shadow black 12 % radius 12 y 8.
- **Glossy pill** (result buttons): capsule with the gradient above; white
  45 %→2 % highlight over the top half; gold border (`#FFF2B8→#FFD14C→#FFF2B8`)
  1.1 % of width; glow in the pill's dark colour; SF icon + text, black
  weight, 6 % of width (big) or 5.2 %.
- **Gem icon**: the `jewel_gem` image (always called gems in text; the file
  kept its old name). Optional sparkle: three white ✦ that twinkle.
- **Progress bar**: 12 dp capsule, white 30 % track, `#FFD84D` fill,
  minimum fill width 12 dp.
- **Timer ring** (Pro): 50 dp; white 20 % disc, 5 dp white 30 % ring,
  5 dp arc clockwise from the top in white / `#FFC74C` / `#FF6B6B` by
  remaining fraction (≥ 50 / ≥ 25 / < 25 %); seconds in the middle.

### 4.5 Motion and effects

| Effect | Spec |
|---|---|
| Confetti | 40 emoji pieces from `🎉🌟⭐️🎊✨🏆💫`, 18–34 dp, spread across the width, fall from above the top to below the bottom over 2–3.5 s, start staggered 0–0.6 s, spin ±360°, fade out |
| Correct-answer burst | 10 gold stars (⭐️ 🌟, 30 dp) in a ring from the tapped answer's centre, drift out 130 dp while fading over 1.8 s |
| Map islands appear | each scales 0.75→1 and fades in, spring, staggered 0.05 s per island |
| Next level ring | the level to play next pulses (scale 1↔1.06, glow 3↔10) every 0.9 s |
| Question change | old question slides out left, new slides in from the right, with fade |
| Page turn | 3D leaf flip: 0.26 s ease-in to 88°, swap, 0.26 s ease-out back; darkening shade on the moving leaf |
| Stars on results | pop in one by one, 0.2 s apart, spring |
| Gem count-up | result gem total counts from 0 in ~22 steps, 45 ms apart |

**Living island backgrounds.** The trail and quiz screens show the island's
background picture with a scrim, plus animated decorations ("sprites")
drifting over it. Motions (t = seconds):

- *driftX*: x wraps across the width at `0.02·speed` per s; y wobbles by `amp·sin`.
- *fall*: y wraps downward at `0.02·speed`; x wobbles.
- *rise*: y wraps upward at `0.025·speed`; x wobbles.
- *bob*: floats in place in a small ellipse.
- *twinkle*: fixed; opacity pulses between 35 % and 100 %.
- optional constant spin.

| Island | Signature (drifts across) | Particles |
|---|---|---|
| Jungle | 🦜 | 11 falling 🍃🍂, 3 drifting 🍃, 6 twinkling yellow fireflies |
| Galaxy | 🛸 | 38 twinkling gold dots, 6 bobbing gold ★, 2 ☄️ streaking across |
| Dino | — | 7 falling leaves, 7 rising orange embers, 3 twinkling ✦ |
| Ocean | 🐠 | 22 rising white bubbles, 7 rising 🫧, 5 twinkling ✦ |
| Explorer | ✈️ | 5 drifting ✦, 6 twinkling warm dots |
| Blossom | 🦋 | 9 falling 🌸🌺🌼🌷🍃, 4 twinkling ✦ |
| Science | 🤖 | 8 rising cyan bubbles, 8 twinkling mint/lilac/white dots, 3 bobbing ✨ |
| Brain | 🦉 | 10 twinkling pink/blue/white dots, 4 bobbing gold ✨ |
| Ancient | 🦅 | 10 falling sand dots, 6 twinkling gold ✦/✨ |
| Champion | 🎈 | 16 falling, spinning confetti dots (7 colours), 7 twinkling gold ★, 3 bobbing ✨ |

Exact sizes, speeds and phases are in `QuizApp/Views/IslandBackground.swift`.
Pause these when the screen is not visible.

**Scrims over backgrounds** (black, top→bottom):
trail `38 % → 10 % → 12 % → 42 %`; quiz `52 % → 30 % → 34 % → 58 %`;
map-level result `55 % → 74 % (22 %) → 76 % (72 %) → 58 %`;
Pro result `night 42 % → 10 % (28 %) → 10 % (62 %) → 45 %`.

---

## 5. Screens

### 5.1 Name Entry
Shown on first launch (when no name is saved), and from the map's name chip.
- Background: homeBackground gradient.
- 👋 (big), title **"Welcome, explorer!"** (editing: **"Change your name"**),
  display 28, ink; **"What should we call you?"** medium 16, inkSoft.
- Text field placeholder **"Your name"**, max **14** characters, trimmed.
- Button **"Let's Go!"** (editing: **"Save"**), nextButton gradient, disabled
  while empty. When editing, a **"Cancel"** button too.

### 5.2 Adventure Map (home)
Artwork `bg_map_frame` (851 × 1847, parchment in the middle, jungle edges;
the gem purse, Daily card, PRO crown and sticker book are painted in).
Shown whole at the largest size that fits; letterbox colour `#032A25`.

Live pieces, as fractions of the picture:

| Piece | Where | Detail |
|---|---|---|
| Gem number | centre (0.193, 0.084), box 0.150 × 0.027 | white, display, ≤ 27 dp, on a `#4A1A06` blurred capsule; animates when it changes |
| Greeting | centre (0.491, 0.193), box 0.182 × 0.024 | "Hi, {name}!" or "Hi there!", map ink, display ≤ 23; tap → Name Entry |
| Daily Challenge tap area | (0.029, 0.106) – (0.294, 0.209) | → Daily round. If played today: dark 42 % overlay with a white ✓ and not tappable |
| PRO crown tap area | (0.752, 0.092) – (0.958, 0.166) | Pro → Pro Hub; no Pro → Pro Unlock page |
| Sticker book tap area | (0.764, 0.184) – (0.969, 0.255) | → Sticker Book |
| Timed Challenge icon | `timed_challenge_icon`, centre (0.869, 0.329), width 0.175 | Pro → Timed briefing; no Pro → Pro Unlock page |
| Trophy Room icon | `trophy_room_icon` (583 × 600), centre (0.869, 0.426), width 0.175 | → Trophy Room; pink count badge top-right when awards > 0 |
| Settings button | centre (0.085, 0.930), min(46, 10.5 % of width) | round, slider icon → Sound settings |
| Island window | (0.115, 0.215) – (0.745, 0.828) | the scrolling trail of islands, faded 2.5 % at top and bottom |

**The island trail inside the window.** Row height = window width × 0.397;
badge diameter = window width × 0.291; badges alternate x = 30 % / 70 % of
the window; a dashed path (map ink 45 %, 5 dp, dash 2 gap 15, round caps)
joins them. Drag to scroll with a flick, clamped at both ends. Taps on an
island must not fire if the finger moved (≥ 8 dp is a drag).

**Island badge.** Circular island picture (`island_*`), white ring 5.5 % of
diameter, shadow. Number in a white circle at top-left (island colour).
Stars capsule at bottom-right: ★ `{earned}/30`. 👑 above when the island is
complete. Island name label under it on a cream tag. **Locked**
(Champion's Summit only): picture greyscale at 55 % opacity, white padlock,
no stars capsule; tapping shows the locked card.

**Locked Summit card.** Dim 35 % backdrop; cream card (max 320 wide,
corner 26, white border); island colour circle with its emoji and a gold
padlock badge; island name; **"Finish all 9 adventures first!"**;
**"{done} of 9 done — play every level of each one, then the Summit opens."**;
button **"Keep playing!"**. Tap outside also closes.

On launch, if a level was open when the app was killed, the map pushes
straight into that island and level (see §7.7).

Music: `music_map`.

### 5.3 Island Trail
- Background: island picture + trail scrim + living sprites (§4.5).
- Header: island name display 28 white with shadow; blurb medium 15 white;
  white capsule with ★ **"{stars} / 30 stars"** in star gold.
- Ten level stops in a zig-zag (x = 32 % / 68 %, row height 128), white
  dashed path (70 %, dash 2 gap 14).
- Each stop: white 78 dp circle, number display 30 in the island's dark
  colour (grey 55 % if locked). Corner mark (26 dp): ▶ on the next level to
  play, 🔒 on locked levels. Below: three small stars (filled `#FFD84D` /
  outlined white 60 %) once played.
- The **next level** (lowest open level with no stars) has a pulsing
  coloured ring.
- **Locked level** tap → card with the level number in an island-colour
  circle and gold padlock: **"Finish Level {N-1} first!"** /
  **"Level {N} opens as soon as you win Level {N-1}. You can do it!"** /
  **"Okay!"**.
- Back chevron top-left (white, on a white 25 % circle).
- Music: the island's track.

### 5.4 Quiz (a map level)
Fits **one screen, no scrolling**. Background: island picture + quiz scrim +
sprites. Bands from top to bottom, with the space divided by this rule:

```
topBar = 46 dp, next = 50, explanation = 56, spacing between pills = 8
rest   = max(160, height − topBar − next − explanation − 48)
pill   = min((rest·0.62 − 24)/4, (width−40)/ (732/183))     // pill height
panel  = min(rest − (4·pill + 24), (width−40)/(733/478))      // question panel height
gap    = clamp((height − used)/4, 6, 18)                       // between bands
```

1. **Top bar**: island emoji + "Level {n}" (bold 16, white) · "{i}/10" on
   the right · progress bar (fraction = answered/total).
2. **Question panel**: picture `quiz_panel` (733 × 478, a parchment scroll in
   a gold frame with a star on top). Question text centred in the opening:
   76 % wide, 56 % high, centred at 60 % of the height; bold, ink, size
   min(23, 11.5 % of panel height), shrinks to fit.
3. **Four answers**: painted pills (732 × 183) in fixed order
   `quiz_pill_teal`, `quiz_pill_red`, `quiz_pill_gold`, `quiz_pill_purple`.
   Text in the cream area: left padding 20 % of width, right 9 %, bold, ink,
   min(20, 30 % of pill height), max 2 lines.
   - After answering: the right answer and the chosen wrong one stay full
     colour with a 4 dp glowing capsule halo (green / red) and a round
     ✓ / ✕ badge at the right end; the other two fade to 60 % and 35 %
     saturation. All answers lock.
   - Crossed out by a hint: 40 % opacity, greyscale, a dark line through the
     text. **Never removed** — the others must not move.
   - Correct tap: success haptic, correct chime, star burst from that pill.
   - Wrong tap: light haptic, soft wrong sound.
4. **Help / fact strip** (always 56 dp so nothing shifts):
   - Before answering: hint buttons (§5.5).
   - After answering: **"Did you know?"** card — 💡, title in the island's
     dark colour, "Read it ›", one line of the explanation. Tap → full card
     over the round (dim 45 %, 💡 "Did you know?" 20, text medium 17, ✕).
5. **Next button**: nextButton gradient, corner 20, **"Next"** or, on the
   last question, **"See My Stars!"** with an arrow. Invisible and disabled
   until an answer is given.

Top-left ✕ (no confirmation): leaves, keeping the saved place.
Answer order is exactly as authored — **do not shuffle** options.

### 5.5 Hints (map levels only)
Prices: Hint 1 = **10 gems**, Hint 2 = **20**, **50-50 Magic = 25**.

- Hint button (cream capsule, gold border, 40 dp): 💡 **"Get Hint"** 💎10;
  after one hint ✨ **"Need more help? Hint 2"** 💎20.
- **50-50 Magic** button 🪄 💎25 sits beside it **only on an untouched
  question** (no hint bought yet).
- Tapping either opens the **hint card** (`hint_card`, 912 × 501, an owl on a
  cloud with a ribbon; text drawn live): title **"Need a Hint?"** /
  **"Need More Help?"** / **"50-50 Magic"**; line **"Use {N} Gems to get a
  clue!"** (50-50: "…for magic!"); detail **"We will give you a little
  clue."** / **"We will remove 1 wrong answer for you."** / **"We will
  remove another wrong answer."** / **"We will remove 2 wrong answers."**;
  buttons Cancel and **"Use {N} Gems"**.
- Confirm: take the gems first. If short → alert **"Not enough Gems yet"**,
  *"This costs {N} Gems, and you have {G}. Keep playing — every right answer
  earns more!"* and reveal nothing. If paid: success haptic, pop sound,
  then reveal.
- What a hint does: Hint 1 shows the **written clue** from `hints.json`
  (every island question has one) in a cream card with 💡; Hint 2 crosses
  out one wrong answer. 50-50 crosses out two at once. A question allows at
  most **two** hints.
- After the clue, a small ✨ 💎20 chip sits beside it for Hint 2. When no
  more help can be bought: 🌟 **"Hint Unlocked!"** /
  "It is down to two answers now — you can do this!".
- Hints reset on every new question and cannot be bought after answering.

### 5.6 Level Result
Over the island background with the result scrim; scrolls if needed.
1. Cheering star picture `pro_result_star` (42 % of width), springs in.
2. Ribbon `pro_result_banner` with the headline in outlined white
   (name part in gold):
   3 stars **"Perfect, {name}!"** / "Perfect!" · 2 stars **"Great job,
   {name}!"** / "Great Job!" · 1 star **"Level Cleared!"** · 0 stars
   **"Almost there, {name}!"** / "Almost There!".
3. Three big stars (10.5 % of width each), lit ones gold gradient with glow.
4. **"You got {score} out of {total}!"** (numbers in gold), or for 0 stars
   **"Get at least half right to earn a star!"**.
5. Row of ✓/✕ marks, one per question.
6. Gem panel (only if gems > 0): plum plate with gold border, crest
   `pro_result_crest`, total counting up, rows: ⭐️ "{n} correct × 5" +n·5,
   🔥 "3 in a row" +5, 🔥 "5 in a row" +10, 🎁 "Perfect round bonus" +20.
7. Reward chest if any award was won (§5.8).
8. **"Review Wrong Answers ({n})"** (teal glossy pill `#1FBFA8 → #0E8277`,
   lightbulb; "Review Wrong Answer" for one) — only when something was wrong.
   Opens Learn from Mistakes (§5.20).
9. **"Play Again"** (pink glossy pill) and **"Back to Trail"** (blue).
- Confetti when 2–3 stars. Success haptic.
- Saving happens once, when this screen first appears (§7).

### 5.7 Celebration popup
Shown 0.35 s after the result appears (§7.8). Black 80 % backdrop, radial
glow in the island colour (gold for a perfect level), 18 faint white rays
slowly turning (one turn per 26 s), confetti.
- Headline (outlined, gold gradient, 8.8 % of width): **"Adventure
  Complete!"** or **"Perfect Level!"**.
- Cup (62 % of width): `cup_gold` (crowned) for an adventure,
  `cup_silver` (star) for a perfect level; springs in from small and
  tilted, then floats gently.
- Adventure only: the island's round badge (17 % of width, gold ring) beside
  the cup's foot.
- Subject (white, 7.2 %): island name, or **"Level {n}"**.
- Line: **"All 10 levels cleared. The {cup title} is yours."** /
  **"{c} out of {t} — not one mistake!"**.
- Button **"Awesome!"** (pink glossy). Tap anywhere also closes.
  Success haptic + chime on open.

### 5.8 Reward chest (inside result screens)
When the round won awards that pay something: black 52 % card with gold
border; **"🎁 Achievement Chest Unlocked!"**, the `trophy_chest` picture
rocking ±5°, **"Tap to open!"**. Tap: chime, then prize lines pop in 0.18 s
apart: 💎 **+{gems}**, **"+1 rare sticker"** (or "+{n} rare stickers"), each
award's emoji and title, then **"Kept in your Trophy Room"**.
Awards with no prize show quietly instead: **"New award!"** /
**"{n} new awards!"** with emoji, title and detail.

### 5.9 Daily Challenge (free)
Tapped on the map card. No briefing — goes straight to a round. Same round
screen and result screen as Pro (§5.13, §5.14), with: 5 questions from
today's island, no clock, no hints, no streak bonuses. Result shows **"Come
back tomorrow for a new set"** (calm pill) instead of Play Again. Locked
until local midnight once its result has appeared. Schedule and picking
rules: `game_rules.json` → `dailyChallenge`.

### 5.10 Pro Unlock page ("what Pro is")
Opened from any Pro lock. Background `pro_info_bg`; header art
`pro_info_header`; a **"Pro includes"** tab (`pro_info_tab`); card
**"Pro Challenges"** listing all 5 modes with their icons
(`pro_mode_*`) on coloured pills; sticker card **"Cute Collection +
Epic Collection"** (labels `pro_info_cute_label`, `pro_info_epic_label`)
showing 4 real cute and 3 real epic stickers, **"All 10 collections
available with gems you earn"**, **"Sticker book pages 6–25 unlock — all 25
yours to fill"**; ⭐️ **"Play more. Collect more. Unlock more fun!"** ⭐️;
gold **"Unlock Pro"** button (crown icon) → Plans; underlined **"Not now"**.
All counts come from the data, never hard-coded.

### 5.11 Plans (buying)
Background `pro_plans_bg`, header art `pro_plans_header`.
- Four perks with icons: `pro_plan_trophy` **"All 5 Pro Challenges"** —
  "Timed, Lightning, Perfect Run, Gems Rush & more!"; `pro_plan_stickers`
  **"All 167 Stickers"** — "Plus all 25 sticker book pages to fill!";
  `pro_plan_chest` **"Extra Rewards"** — "More gems from every Pro round you
  play!"; `pro_plan_globe` **"New Content First"** — "Be the first to play
  new adventures and updates!".
- Two plan cards, **Yearly selected by default**: Monthly "₹99 / month",
  *"Great for a short adventure!"*, "Cancel anytime"; Yearly "₹599 / year"
  with the **Best Value** ribbon (`pro_plan_best_value`), **"That's only
  {price/12} / month!"** and **"Save {n}%"** — both worked out from the real
  store prices.
- Buy button **"Start Your Pro Adventure"** → (while products are not
  available: **"Subscriptions not set up yet"**).
- Tagline "Same curious mind. A brighter tomorrow! 💗".
- Footer: **Terms of Use | Privacy Policy | Restore Purchases**.
- Messages: "Subscriptions are not set up on this build yet." · "Could not
  reach the App Store. Please try again." · "Waiting for approval. Pro will
  start once it is approved." (parent approval) · "That purchase could not
  be completed." · "Your Pro subscription is back." · "No previous purchase
  was found on this account." · "Could not restore purchases just now."
  (Say "Google Play" instead of "App Store" on Android.)

### 5.12 Pro Hub
One painted scene `pro_hub_scene` (941 × 1672), scrolls; letterbox
`#092625`. Live: back area (0.022, 0.010, 0.100, 0.050); gem count
(0.800, 0.011, 0.098, 0.033). Four card slots:

| Mode | Card (tap) | Tagline box | Payout box |
|---|---|---|---|
| Lightning Round | (0.027, 0.264, 0.470, 0.258) | (0.054, 0.417, 0.193, 0.047) | (0.128, 0.477, 0.198, 0.034) |
| Perfect Run | (0.503, 0.264, 0.470, 0.258) | (0.550, 0.417, 0.190, 0.047) | (0.628, 0.474, 0.202, 0.037) |
| Gems Rush | (0.027, 0.545, 0.470, 0.258) | (0.054, 0.711, 0.202, 0.049) | (0.128, 0.767, 0.198, 0.039) |
| Category Master | (0.503, 0.545, 0.470, 0.258) | (0.539, 0.717, 0.218, 0.044) | (0.628, 0.770, 0.202, 0.039) |

Tagline text = `mode.tagline` (size 2.15 % of width); payout = **"up to {N}
gems"** (2.7 %). Gems Rush's painted title says "Jewel Rush", so its title
is drawn live in (0.082, 0.548, 0.256, 0.104) at 7.3 %. Tapping a card opens
its briefing. Music `music_pro`.

### 5.13 Briefings (before each Pro round)
Full-screen painted page per mode, shown whole and scrollable. Live text:
**"Up to {N} gems!"** (outlined, N in gold), **"5 gems per correct
answer"**, **"+ {bonus} bonus gems for a perfect run!"**, where
bonus = best possible − questions × 5. Tap areas for close and start.

| Mode | Art (w×h) | Close | Start | Headline | Line 1 | Line 2 |
|---|---|---|---|---|---|---|
| Timed | `pro_brief_timed` 941×1671 | (0.862,0.008,0.126,0.080) | (0.034,0.758,0.932,0.114) | (0.245,0.620,0.550,0.056) | (0.245,0.679,0.550,0.029) | (0.245,0.708,0.550,0.030) |
| Lightning | `pro_brief_lightning` 941×1671 | (0.862,0.008,0.126,0.080) | (0.060,0.752,0.880,0.100) | (0.245,0.623,0.550,0.056) | (0.245,0.681,0.550,0.029) | (0.245,0.710,0.550,0.030) |
| Perfect Run | `pro_brief_perfect` 941×1671 | (0.862,0.008,0.126,0.082) | (0.150,0.728,0.710,0.117) | (0.245,0.606,0.545,0.054) | (0.245,0.663,0.545,0.028) | (0.245,0.691,0.545,0.029) |
| Gems Rush | `pro_brief_gems_rush` 852×1846 | (0.026,0.013,0.092,0.042) | (0.130,0.690,0.740,0.060) | (0.250,0.588,0.510,0.037) | (0.250,0.626,0.510,0.021) | (0.250,0.647,0.510,0.021) |
| Category Master | `pro_brief_category` 852×1846 | (0.026,0.013,0.092,0.042) | (0.245,0.848,0.510,0.060) | (0.245,0.291,0.515,0.036) | (0.245,0.328,0.515,0.020) | (0.245,0.348,0.515,0.020) |

Category Master also shows the gem purse at (0.800, 0.011, 0.100, 0.032)
and ten painted island tiles to choose from — rows y = 0.375–0.478,
0.487–0.590, 0.598–0.701 × columns x = 0.030–0.325, 0.345–0.655,
0.675–0.970, plus the tenth at (0.290, 0.710, 0.420, 0.103). The chosen tile
gets a glowing gold border. Start without a choice: error haptic and
**"Pick a category first"** under the button.

### 5.14 Pro Round
Same layout as §5.4 (no hints, no clue). Top bar: mode emoji + title, the
🔥 streak counter with **×2** (Gems Rush), "{i}/{n}", the timer ring (Timed,
Lightning), progress bar, and for Perfect Run a red banner ♥ **"One life — a
wrong answer ends the run"** (top bar 86 dp instead of 52). When the clock
runs out the question counts as wrong and the fact strip's title becomes
**"Time's up!"**. Perfect Run: a wrong answer still shows its fact, then
**Next** ends the round. Questions are drawn fresh and shuffled each play.

✕ / back opens the **Leave Challenge** dialog (painted `leave_dialog`,
908 × 526; wording is in the art: "Leave Challenge?", "If you leave now, the
gems from this round won't be saved.", **Keep Playing** / **Leave**). Tap
areas: Keep (0.134, 0.665, 0.430, 0.198), Leave (0.575, 0.673, 0.306,
0.183). The clock stops while it is open; tapping outside = Keep Playing.
Nothing is saved for an abandoned round. Music: the mode's track.

### 5.15 Pro Result
Background `pro_result_bg` with the Pro scrim. Headline: **"Flawless,
{name}!"** (perfect) · **"So Close!"** (Perfect Run ended by a wrong
answer) · **"Well played, {name}!"** (at least half right) · **"Good Try!"**.
Line: "You got {s} out of {n}!" or "You got {s} right before the run
ended." Gold badge **"New personal best!"** when the score beats the saved
best for that mode. Marks row, gem panel (✅ "{n} correct × 5", 🔥 "3 in a
row (double)", 🔥 "5 in a row (double)", 🎁 "Perfect round bonus" or
"Perfect Daily bonus", 🏁 "{mode} completed"), reward chest. Buttons: **Review Wrong Answers** (when any were
wrong, §5.20), **Play Again** + **Back to Pro** (or **Back to Map** for the Daily). Confetti when
perfect or at most one wrong.

### 5.16 Sticker Book
Full screen, background `#9EC7FF → #DBCCFF → #FFD9F2`.
- Book: cover gradient rounded 30 with white 40 % border; one page shown at a
  time inside it (58 % of the screen height), page tint cycles by page,
  rounded 24, white 3 dp border, soft spine shadow, faint page number at the
  bottom right. Pink round ✕ top right, ‹ › arrows at the sides (grey when
  there is no page that way). Swipe > 40 px also turns.
- Under it: **"Add Stickers"** (nextButton gradient, ⊕) and **"Text"**
  (pink) buttons; then "Page {p} of 25", a gold **"Pro page"** chip on a
  locked page, and a **"Tips"** chip.
- **Pages 6–25 without Pro**: still turn and can be looked at, but are
  covered by a 62 % white veil with a gold border, the drawn **crown lock**,
  **"Pro Page"**, **"Pages 6–25 unlock with Pro"** and a gold **Unlock**
  pill. Any attempt to add or edit there opens the **page gate**:
  **"Unlock full sticker book with Pro."** / "Pages 1–5 are yours to fill.
  Pro unlocks pages 6–25, and every sticker in the shop." / **See Pro**,
  **Keep looking**. Stickers placed earlier on those pages stay visible.
- **Placed sticker**: 74 dp base, drag anywhere (kept within 5–95 % of the
  page), pinch to resize (×0.5 – ×2.6), long-press 0.6 s to remove (the
  sticker stays owned and can be placed again).
- **Text box**: width max(120 dp, 30 % of page), "Tap to write…"
  placeholder, max 120 characters, **Done** to finish; drag within 8–92 %;
  long-press 0.6 s removes it. New boxes appear at (0.5, 0.42).
- New stickers land in the middle of the current page, with a pop sound.
- **Tips card** (shown automatically the first time, then from Tips):
  ✨ "Your Sticker Book", five rows — ✋ Move it, ✏️ Write, 🤏 Resize,
  🗑 Take it off, 📖 Turn over (texts in `game_rules.json`) — and **"Got it!"**.
- Music `music_book` (falls back to `music_map`).

### 5.17 Sticker Shop (sheet over the book)
- Top: collection name or **"Sticker Shop"**, gem count, back when inside a
  collection.
- First view: **"Pick a collection to explore!"** — ten collection cards
  (emoji, name, "{n} stickers").
- Inside a collection: "Buy stickers with your gems, then tap one to stick
  it in your book!", then **"🌸 Cute Collection"** "50 gems each" and
  **"✨ Epic Collection"** "100 gems each", grids of tiles (min 96 dp wide).
- Tile states: **owned** → green border, **"Place"** (tap places it on the
  current page and closes the shop); **needs Pro** → orange **🔒 PRO** tag
  (tap → Pro Unlock page); **affordable** → 💎 price in gem pink (tap buys
  it, success haptic); **too expensive** → price in grey (tap: error haptic).
- Free without Pro: the first cute sticker of each collection.

### 5.18 Trophy Room
Full screen, one continuous scroll on wall colour `#5D3E31`:
1. Scene `trophy_room_scene` (941 × 1672). Live:
   - Player's name **"{Name}'s"** above the painted "Trophy Room" sign, at
     (0.283, 0.044, 0.362, 0.054), black weight 7.8 % of width, gold
     gradient with a `#5C290D` outline.
   - **"{won} of 64 won"** at (0.375, 0.193, 0.250, 0.032).
   - Four grand cups: "{n} / {target}" and a progress bar in each slot —
     numbers at (0.240, 0.374), (0.567, 0.374), (0.240, 0.574), (0.567, 0.574),
     each 0.180 × 0.021; bars just below (0.013 high); bar colours green,
     blue, gold, pink.
   - Ten island tiles, two rows of five — y 0.672–0.795 and 0.808–0.930,
     x 0.030–0.215, 0.222–0.407, 0.414–0.599, 0.606–0.791, 0.798–0.983 →
     open that island's ladder.
   - Back area (0.028, 0.013, 0.094, 0.051); a round brown ✕ with a gold ring
     at the top right.
2. `trophy_achieve_head` (941 × 305) — the "Achievements" heading.
3. Nine badge rows (award cards), colours cycling through nine gradients.
4. `trophy_achieve_foot` (941 × 368).

**Award card**: emoji in a circle, title (black 4.6 %), detail, progress bar,
**"Completed!"** or **"{n}/{target} — only {left} more!"**; at the right a
✓ **"Done!"** when won, otherwise the chest picture and ›.

**Island ladder sheet**: island background, round badge, island name
(outlined gold), tally, "EXPLORE · LEARN · GROW", the island's five award
cards (Bronze, Silver, Gold, Explorer Cup, Master Crown), "Every Question
Makes You Stronger!".

The Ultimate Adventurer award is counted in "of 64" but has no row of its own.

### 5.19 Sound settings (sheet)
⚙️ **"Sound"**; toggle 🎵 **"Music"** — "A gentle tune while you play";
toggle 🔔 **"Sound Effects"** — "Chimes, page turns and taps"; when music
is on, 🔉 **"How loud"** slider 10–100 % with the percentage; 💡 "The music
always sits well under the questions, and drops back on its own whenever
anything is being read aloud."; **Done**. Changes apply immediately.

### 5.20 Learn from Mistakes (Review Wrong Answers)
Full screen over the result, on the island's (or mode's) gradient with a
black 18 % wash. Opened from either result screen; free, no gems.
- Header: ✕ (back to results), **"Learn from Mistakes"**, subtitle
  "{island} · Level {n}" or the mode title; progress dots (gold for done).
- One wrong question at a time. White card: "Question {n}" chip in the
  island's dark colour, "{i} of {total}", the question (bold 21), and a
  guide line: "Can you find the right answer this time?" / "⏰ Time ran out
  on this one. Can you find the right answer?" / "Not quite — try another
  one!" / "Yes! You got it this time! 🎉" / "Yes! You worked it out! 🎉" /
  "Here is the right answer. Now you know it! 💡".
- Four answer rows (letter badge A–D, bold 18). The answer picked in the
  round is already crossed with a red ✕ and **"You picked this"**, and cannot
  be tapped. Tap another: wrong → red ✕, crossed out, soft wrong sound; right
  → green ✓ with glow, correct chime. Underlined **"Show me the answer"**
  reveals it without a try.
- Once solved or shown: the cream "💡 Did you know?" card with the
  explanation, and **"Next Mistake"** / **"All Done!"** (nextButton gradient).
- End card: 🌟 (all fixed alone) or 📚; "You fixed them all, {name}!" /
  "Great learning, {name}!"; "You worked out {x} of {n} by yourself. Now you
  know them all!"; "Play again to win more stars!"; **"Back to Results"**.
- Needs the answer tapped on each question: record it alongside the
  right/wrong list (and in the resume save, key `picks`, null when the clock
  ran out).

---

## 6. Game rules (summary)

Full detail: `data/game_rules.json`.

- **Stars** per play: ≥ 90 % → 3, ≥ 70 % → 2, ≥ 50 % → 1. A level is
  *cleared* with ≥ 1 star. The best result is kept.
- **Gems** per round: 5 per correct; +5 for a streak of 3 and +10 for a
  streak of 5 (each at most once, from the longest streak); +20 for a
  perfect round. Map levels pay **every** time they are played (max 85).
- **Unlocks**: islands 1–9 always open; Champion's Summit needs all of 1–9
  complete. Level N needs level N−1 cleared.
- **Pro modes**:

| Mode | Qs | Clock | Special | Bonus | Best gems |
|---|---|---|---|---|---|
| Daily Challenge (free) | 5 | — | once a day, no streak bonuses, perfect +5 | +20 | 50 |
| Timed Challenge | 10 | 15 s | medium questions | +10 | 95 |
| Lightning Round | 10 | 8 s | easy questions | +10 | 95 |
| Perfect Run | 10 | — | one wrong ends it; 3 easy, 4 medium, 3 hard | +20 | 105 |
| Gems Rush | 10 | — | streak bonuses ×2; 3 easy then 7 medium | +10 | 110 |
| Category Master | 15 | — | one island, 1 from each of levels 1–5 and 2 from each of 6–10 | +20 | 130 |

  The completion bonus is paid only if every question was answered (so not
  for a Perfect Run that ended early).
- **Awards**: 64 — see `achievements.json`. After every banked round, every
  award whose total has reached its target is won, pays its gems (which can
  win further awards — repeat until nothing new), and is shown in the chest.

---

## 7. Behaviour that is easy to get wrong

### 7.1 Banking a map level (once, when the result screen appears)
1. Save stars (keep the best).
2. Note the level's 10 questions as "seen today" for the Daily Challenge.
3. Add gems.
4. Save best correct answers for the level (keep the best).
5. Add to lifetime totals: questions answered, correct, gems earned, best
   streak; if 10/10, perfect levels +1.
6. Award any newly earned achievements; remember which (for the chest and
   the celebration).
7. Clear the level's resume save.

### 7.2 Banking a Pro round
Gems; mark the Daily as played today (Daily only); lifetime totals; rounds
played in that mode +1; Perfect Run won if it finished with no wrong
answer; award achievements; save best score per mode and say if it is new.
An abandoned round banks nothing.

### 7.3 Island progress for awards
"Right in {island}" counts the **sum of the best correct answers of each
level** (out of 100) — not lifetime answers — so it is reached by
mastering levels, not replaying one.

### 7.4 Hint money
Hints are paid from the balance but never reduce "gems earned" (so spending
never moves a child away from the Gem Hunter badge).

### 7.5 Stickers won as prizes
Master Crowns, the Diamond Trophy and the Ultimate award hand over a
sticker outright — owned even without Pro.

### 7.6 Pro entitlement
Only the store switches Pro on. Never grant Pro from a button. Before the
products exist, show "not set up" rather than unlocking. Re-check
entitlement on launch and when the plans screen opens; if the store says
the subscription has lapsed, lock again.

### 7.7 Resume a half-played level
Android kills background apps freely, so this matters even more than on
iOS. Save after every answer, Next and hint: island, level, question index,
score, results, selected option, answered?, crossed-out answers, clue, and
the question text (to detect content changes). Restore when the level opens;
if the app was killed with a level open, reopen it at launch (Map → trail →
level). ✕ keeps the save but stops the auto-reopen. Finishing or Play Again
clears it. Throw the save away if the question text differs or the numbers
do not add up. Pro rounds are never resumed.

### 7.8 Celebrations
Adventure Complete: when this round newly won the island's **Explorer Cup**
(its 10th level just cleared) — once per island, ever. Otherwise Perfect
Level: every 10/10. Show 0.35 s after the result appears.

### 7.9 Daily Challenge set
Same five questions all day (save the set with the day number); new set at
local midnight; consecutive weekend days never land on the same island. Use
the SplitMix64 generator seeded with `dayNumber × 2654435761` for parity
with iOS (not required — any stable daily seed works).

---

## 8. Data files — field reference

**questions.json** → `islands[]`: `id` (0–9, map order), `name`, `emoji`,
`accentEmoji`, `badgeImage`, `backgroundImage` (iOS asset names; Android
name = snake_case, see `assets.json`), `blurb`, `palette{start,end}`,
`levels[]` → `number` (1–10), `difficulty`, `questions[]` → `prompt`,
`options[4]`, `correctIndex` (0 = A), `explanation`. Correct answers are
spread exactly 250 / 250 / 250 / 250 across A–D.

**pro_questions.json** → `tiers.easy|medium|hard[]` (30 each), same
question fields.

**hints.json** → `clues{ "<exact prompt>": "<clue>" }` (1,000 entries, one
per island question; none for Pro questions).

**stickers.json** → `categories[]`: `id`, `name`, `emoji`, `cute[]`,
`epic[]` → `id` (saved — never change), `image`, `cost`, `fallbackEmoji`,
`description`. Category order is the shop order; the first cute sticker of
each is the free sample.

**achievements.json** → `adventureLadders[]` (5 rungs per island),
`grandCups[]`, `badges[]`, `ultimate`; each with `id` (saved — never
change), `emoji`, `title`, `detail`, `measure`, `target`, `gems`, optional
`stickerReward`. `measures` explains each measure.

**assets.json** → `images[]`: `name` (iOS), `android`, `file`, `w`, `h`,
`transparent`, `kb`, `usedBy`; `unreferenced` (not used anywhere — skip);
`sounds[]`; `appIcon`.

---

## 9. Saved data

Everything is saved on the device. Mirror these as DataStore keys (keep the
names; they make a future backup/transfer format obvious).

| iOS key | Contents |
|---|---|
| `quizspark.progress.v1` | `{ "islandId-level": stars }` |
| `quizspark.bestCorrect.v1` | `{ "islandId-level": best correct }` |
| `quizspark.jewels.v1` | gem balance (int; "jewels" is historic) |
| `quizspark.tally.v1` | lifetime totals `{questionsAnswered, correctAnswers, gemsEarned, bestStreak, perfectLevels, perfectRunWins, proRounds{modeId:n}}` |
| `quizspark.achievements.v1` | set of won award ids |
| `quizspark.stickers.owned.v1` | set of owned sticker ids |
| `quizspark.stickers.placed.v1` | `[ {id, stickerID, page, x, y, scale, rotation} ]` |
| `quizspark.notes.placed.v1` | `[ {id, page, x, y, text} ]` |
| `quizspark.pro.best.v1` | `{ modeId: best score }` (Gems Rush is `jewelRush`) |
| `quizspark.pro.daily.v1` | date the Daily was last finished |
| `quizspark.daily.set.v1` | `{day, keys[5]}` — today's Daily questions as `"island.level.index"` |
| `quizspark.daily.recent.v1` | `{ "island.level.index": day }` seen in the last 21 days |
| `quizspark.quiz.inProgress.v1` | `{ "islandId-level": resume snapshot }` |
| `quizspark.quiz.openWhenLeft.v1` | `"islandId-level"` to reopen at launch |
| `quizspark.playerName` | name |
| `quizspark.music.on`, `quizspark.effects.on`, `quizspark.music.volume` | sound settings (defaults on, on, 1.0) |
| `quizspark.book.tipsSeen` | sticker-book tips shown |
| `quizspark.pro.active` | Pro cached flag — on Android derive it from Play Billing instead |

Question ids on iOS are regenerated each launch, so anything that remembers a
question uses `island.level.index` (or, for hints, the prompt text).

---

## 10. Audio

| File | Use |
|---|---|
| `correct.wav` | right answer (with success haptic) |
| `wrong.wav` | wrong answer, played at 45 % (light haptic) — an `oops.wav` was planned to replace it |
| `pageflip.wav` | sticker-book page turn |
| `stickerpop.wav` | sticker placed, text box added, hint bought |
| `music_map.mp3` | the theme; loops seamlessly |

Music plays at 18 % × the volume slider, under everything, and crossfades
0.9 s between tracks. Planned per-place tracks (not yet made — fall back to
`music_map`): `music_jungle … music_champion` (one per island, same tune on
different instruments), `music_pro`, `music_book`, `music_timed`,
`music_lightning`, `music_perfect`, `music_jewel`, `music_category`,
`music_daily`. Lower the music to 25 % while TalkBack is speaking or another
app takes audio focus. Respect silent mode for effects. Stop music when the
app goes to the background; resume on return.

**Haptics**: success (correct, purchase, prize), error (cannot afford,
invalid action), light tap (every button). On Android use
`HapticFeedbackConstants.CONFIRM` / `REJECT` / `CLOCK_TICK` (or
`VIRTUAL_KEY`).

---

## 11. Google Play setup (differences from Apple)

- **Billing**: create one subscription product `quiz_island_pro` with two
  base plans, `monthly` (P1M, ₹99) and `yearly` (P1Y, ₹599), auto-renewing.
  Grant Pro when an active purchase for that product exists; acknowledge
  purchases; re-query on launch (`queryPurchasesAsync`) — that is "Restore".
  Show prices from `ProductDetails`, never hard-coded.
- **Families policy**: the app is aimed at children and adults. In Play
  Console's *Target audience and content*, if you include ages under 13 the
  app joins Google's **Families** requirements (no ads SDKs that are not
  family-certified, privacy policy, appropriate content). Check the current
  policy before choosing the age groups — it is the Android counterpart of
  Apple's Kids-category decision.
- **Data safety form**: no data collected, no data shared; purchases are
  handled by Google Play.
- **Content rating**: complete the IARC questionnaire (no violence, no user
  content, no gambling) — expect Everyone / PEGI 3.
- **Store screenshots**: real captures from a phone emulator only — the iOS
  submission was rejected once for promotional artwork in screenshots.
- **Size**: the PNGs are about 126 MB. Convert to WebP in Android Studio
  (lossless for transparent images) before release; ship as an App Bundle.
- **Links**: the same support and privacy pages work for Android; update the
  privacy page to say Google Play handles purchases.

---

## 12. Lessons carried over from iOS

- **Never shuffle answer options** — the saved resume state, the hint
  crossing-out and the even A–D spread all assume authored order.
- **Never rename saved ids**: sticker ids, award ids, `jewelRush`.
- **Free Pro must be impossible**: an early iOS build had a test button that
  granted Pro for free; devices that tapped it kept Pro until a migration
  cleared it. On Android derive Pro only from Play Billing.
- **Check the artwork itself**, not just the files: one sticker (Explorer
  girl, `sticker_x01`) was drawn with three arms and shipped; it has been
  replaced. Review every sticker at full size.
- **Respect transparent margins** when spacing icons (the Timed and Trophy
  icons have very different empty space inside their canvases).
- **Locked things must always answer a tap** with a friendly card that
  names what to do next — never silence.
- **Text over art must not follow the system font size** (§4.2).
- Painted wording can only change by repainting: keep that in mind before
  translating the app.

---

## 13. Build checklist

1. Project: Compose, portrait, light theme, label "Quiz Island".
2. Run `export_assets.py`; convert images to WebP; make the adaptive icon.
3. Load the six JSON files; build the domain model from them.
4. DataStore with the §9 keys.
5. Screens in order: Name → Map → Trail → Quiz → Result → Celebration →
   Hints → Daily → Sticker Book & Shop → Trophy Room → Settings → Pro hub,
   briefings, rounds, result → Pro Unlock page → Plans + Billing.
6. Resume (§7.7) and process-death testing (Developer options → *Don't
   keep activities*).
7. Audio and haptics.
8. Verify against iOS on the same device size: positions of live text on
   the map, hub, briefings and Trophy Room.
9. Play Console: subscriptions, Families/target audience, Data safety,
   content rating, screenshots, internal testing track.
