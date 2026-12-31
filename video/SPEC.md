# SPEC: "One Day in Glass", the Material Glass show reel

Storyline A from [`STORYLINES.md`](STORYLINES.md). This is a director's brief, not a build: it holds the flow, the numbers and the shot list. What to record is in [`CAPTURE.md`](CAPTURE.md).

```text
GOAL:    The viewer finishes thinking "every pane on that desktop is real glass, and it lives through the day
         with me", then opens the repo.
OUTPUT:  HyperFrames, 1920 x 1080, 60 fps (the shell's springs are tuned for 60 Hz, source footage is 60 fps)
TIME:    156 s x 60 fps = 9360 frames. Music 120 BPM -> 30 frames/beat, 120 frames/bar (2.0 s), 78 bars.
         Every act and nearly every shot starts on a bar line.
```

## Flow

```mermaid
flowchart LR
    A1["Act 1 · Dawn 0–16 s<br/>06:12 lock → unlock → 07:00 light → name"] -->|"island clock roll"| A2["Act 2 · Morning 16–40 s<br/>08:30 widgets, weather, Spotlight, windows, snap, dock"]
    A2 -->|"island roll (in place)"| A3["Act 3 · Midday 40–64 s<br/>11:10 Alt+Tab, Overview, Show Desktop, clipboard, share, OSD"]
    A3 -->|"island clock roll"| A4["Act 4 · Afternoon 64–84 s<br/>15:20 agents, toasts, Focus, Control Center"]
    A4 --> A5["Act 5 · Evening 84–106 s<br/>17:00 dark flip → PLAY → music recolours everything"]
    A5 -->|"island clock roll"| A6["Act 6 · Night 106–140 s<br/>20:00 Settings: 4 tabs, glass x-ray → 23:40 lock"]
    A6 --> A7["Act 7 · 140–156 s<br/>claim → end card"]
```

| Story beat | Seconds | Share | Job |
|---|---|---|---|
| Hook | 0–8 | 5% | Glass catches the dawn light on the lock screen, then unlocks |
| Reveal | 8–12 | 3% | 07:00: the schedule switches to light mode, and **Material Glass** lands |
| Proof | 12–92 | 51% | The working day as verbs: *glance, launch, snap, switch, drag, capture, share, delegate, silence, tune* |
| Payoff | 92–106 | 9% | Press play, and the album art recolours the whole desktop, twice (59–68% in) |
| Proof II (the how) | 106–140 | 22% | Settings: four tabs, the shader taken apart, then a cancelled shutdown and lock |
| Claim | 140–146 | 4% | "Glass that keeps time" |
| End card | 146–156 | 6% | Wordmark refracted through real-shader glass, repo URL, hold |

There is no "tension" beat because this is a show reel. The forward pull comes from the clock: every act is a later hour, and the viewer knows the day is moving toward night.

---

## LOOK

**The medium is the product's own Liquid Glass, filmed and never redrawn.** Its numbers are the live `liquid-glass.json` dark profile:

- **Glass, dark profile:** refraction thickness 36 px, index of refraction 1.96, dispersion 14, blur radius 10 px, glare 42%, Fresnel rim 18%, dark edge 18%, shadow 35% / 26 px / offset (0, −10).
- **Glass, light profile:** index of refraction 2.75, tint white at alpha 0, adaptive scrim 0.28, glare 53%, shadow 18%.
- **Desktop worlds:** the real desktop on its own wallpapers, in two lighting states.
  - Light mode: `wallpaper-light`, currently `nago.png`.
  - Dark mode: `wallpaper-dark`, currently `unika.png`.
- **Macro world:** a single pane filmed at output scale 2.0, so the bevel, dispersion fringes and glare fill the frame natively sharp (Acts 1, 6 and 7).
- **Island world:** the Dynamic Island pill grown to fill the frame at each seam. It is solid `#000000` with `#FFFFFF` digits in dark mode, and solid `#FFFFFF` with `#000000` digits in light mode. This is a solid-colour rebuild, which is legitimate because the real island uses no shader.

**Ink:** the live Material 3 `on_surface` of the footage's mode, sampled from `~/.local/state/material-glass/theme.json` at capture time. Today's values are dark `#e3e2e5` and light `#2a1613`.

**Accent:** the live Material 3 `primary` at that moment (today: dark `#acc9ea`, light `#bc0002`). The accent changes with the wallpaper and album art, and that change is part of the story. Accent is rationed to:
1. one word in a title line,
2. the payoff (which is the product's own recolour),
3. the claim word "time",
4. the end-card URL underline.

**Type:**

| Role | Face, weight, size | Tracking | Notes |
|---|---|---|---|
| Display | Adwaita Sans 700, 68 px (6.3% of height) | −1.5% | One line at a time, at most 6 words |
| Name and claim | Adwaita Sans 800, 112 px (10.4%) | −2.5% | |
| Island digits | Adwaita Sans 600 | | Tabular numerals (`font-feature-settings: "tnum"`) |
| Shader step names | Adwaita Sans 600, 34 px | | The only small line, and it is real information |
| Icons | Material Symbols Rounded | | Same as the shell |

Fonts are copied from `/usr/share/fonts/adwaita-sans-fonts/` and `/usr/share/fonts/material-icons-fonts/` into `assets/fonts/` and loaded with `@font-face`.

**Title legibility on top of footage:**
- Use ink matched to the mode, plus `text-shadow: 0 2px 18px rgba(0,0,0,.35)` in dark mode, or `rgba(255,255,255,.35)` in light mode.
- Never dim, scrim or blur the footage behind a title.
- Titles sit in the emptiest third of the wallpaper (usually lower-left, x = 144 px, baseline y = 900 px), inside the 80% title-safe box.

**Keycaps** (the only drawn UI, for keyboard-driven moments):
- Size: 72 px tall, radius 14. Fill is the mode's `surface_container_high`, border is 1.5 px `outline_variant`.
- Label: Adwaita Sans 600, 32 px. Each key is at least 72 px wide with a 12 px gap; arrows use Material Symbols.
- Shadow: `0 8px 24px rgba(0,0,0,.28)`.
- Placement: centred over the action, 240 px above the bottom edge (it never covers the OSD pill at bottom 92 px or the dock).

**Light and depth:**
- No added vignette, grain, glow or colour grade. The lock screen's own vignette is the product's.
- The only post blur is a transition blur on wrappers, which never stays on screen at rest.

## OBJECTS

These must read as themselves without a label. All of them are real footage unless marked.

- **The Dynamic Island:** a 26 px logical (32.5 px on screen) pitch-black or pure-white pill at top centre, with a tabular clock. It is the film's carrier: the eye returns to it at every act boundary.
- **The glass panes:** top-bar left and right pills, dock, widgets, every popover, toasts, OSD. Each is recognisable by its refraction of the wallpaper (a visible bend and RGB fringe at the bevel) and a moving glare stripe. If a frame shows glass that does not visibly bend what is behind it, that frame fails.
- **The windows:** Files (Nautilus), kitty, and Helium on the repo's GitHub page. Each has the custom SSD titlebar (34 px, minimize/maximize/close).
- **The cursor:** Bibata-Modern-Classic recorded at size 64 (6% of frame height), so clicks read on a phone.
- **The album art:** two real tracks with strongly different covers (one warm, one cool), so the two recolours read as different.
- **Keycaps (drawn):** they look like keys and are pressed on the frame the shortcut fires.

## MOTION

| Role | Curve | Duration |
|---|---|---|
| Enter (titles, keycaps) | `expo.out` | 30 f |
| Exit | `power3.in` | 15 f (exits are half the entrance) |
| Camera punch / pull on footage | `power3.inOut` | 30 f; horizontal motion blur peaks at 15 px full-frame. Root uses `data-motion-blur="on"` |
| Colour flood | product-driven (the real 650 ms wallpaper crossfade and the theme relight) | We never add one |
| Zoom-through / grow | `power3.in` | 24 f; return `expo.out` 30 f |
| HTML springs | copied from `mg-animate` `mg_open`: damping ratio ζ = 0.78, ω = 23 | Closed-form spring of `t`, so any frame renders on its own |

- **Titles:**
  - Per word: `blur(6px)` → 0 and opacity 0 → 1 in 8 f, 4 f apart, no translate.
  - The name and the claim go per letter: 6 f apart, opacity 0.3 → 1, 4 px blur.
  - A landed title is dead still. It exits with a 12 f blur-out.
  - Hold: 30 f + 18 f per word. The film's last line holds at least 2 s.
- **Keycaps:**
  - Enter: drop in 12 f `expo.out` from 8 px above.
  - On the action frame: press 4 px down over 3 f, release over 5 f.
  - Hold 36 f, then exit with a 10 f blur.
  - Chords press left to right, 3 f apart. No bounce.
- **Camera framings** on 1.25-scale footage:
  - **W** = 1.0 (whole desktop)
  - **P** = 1.4–1.6 (one pane)
  - **C** = 1.8–2.0 (one control), only ever taken from a 2.0-scale macro capture so text stays at least 26 px.
  - Moves arrive on the control the cursor needs, then hold while the UI acts.
- **Speed:**
  - Shell animations always play at 1.0×.
  - Typing, cursor travel and settings scrolling may ramp to 1.5–2.5× (`data-automation` rate lane), never during an animation.
  - The payoff runs entirely at 1.0×.
- **Island seams** (the act boundary device, built from `slot-machine-roll` + `zoom-through-transition`):
  - **Seam A, grow:** used at 16, 64 and 106 s.
    1. Frame N: an HTML island matched to the footage island (same width, 32.5 px tall, radius 16.25) covers it, and the footage freezes.
    2. Frames N to N+24: the pill grows to 1500 × 432 px (`power3.in`), radius = h/2, while the footage behind blurs to 15 px and fades out over 18 f.
    3. Frames N+24 to N+54: the digits slot-roll to the new time, 6 f per step. Minutes roll before hours, and the last digit lands on the bar's downbeat.
    4. Frames N+54 to N+84: the pill shrinks back into the next footage's island position (`expo.out`) while the new footage sharpens from 15 px to 0 underneath it.
  - **Seam B, in place:** used at 40 and 134 s.
    1. The camera punches 1.0 → 1.35 toward top centre over 18 f.
    2. The HTML island digits roll at that scale over 30 f.
    3. A hard cut to the new footage at the same 1.35 punch, which then pulls back to 1.0 over 24 f.
- **Other transitions** (five kinds in total, each with a cause on screen):

  | Kind | Where |
  |---|---|
  | Island seams A and B | act boundaries |
  | Real colour floods | the product's own theme flips at 07:00, at 17:00 and on each album change; we never cut across them |
  | Iris from the Play keycap | into the payoff, 9 f |
  | Whip | Alt+Tab into Overview, 15 f horizontal smear |
  | Object becomes the world | the Settings popover grows to fill the frame |

  Inside an act, hard cuts fall on the fastest frame of a move. No two consecutive seams use the same kind.

---

## SHOTS

Frames are at 60 fps. Framings are W, P and C as defined above. "Reads" lists title text with its on-screen window, and the product's own on-screen text is read where noted. Footage ids refer to [`CAPTURE.md`](CAPTURE.md).

### Act 1: Dawn (06:12 → 07:00) · bars 1–8

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S01 | 0–240 (0.0–4.0) | **Frame 0 is the thumbnail:** a macro (C) of the lock-screen clock card's top-left bevel. The glare stripe walks along the curve and warms from moon blue to dawn amber (`overrideHour` 5.6 → 6.4 during capture), and the wallpaper bends through the bevel with RGB fringes. f144–210: pull 2.2 → 1.0 with a blur swap from the macro clip to the full lock screen (`06:12` clock, circular CAVA ring around the album art, Antigravity status card). | "Locked, still listening" f156–228 | Bed intro: pad and one pluck on f0 | Password field focused |
| S02 | 240–480 | P 1.4 on the input card. 8 password dots, 4 f apart (ramp 2×). **Enter lands on f360, the bar.** "Unlocking…" appears, the lock surface fades out, and the desktop springs in (top-bar pills, island, widgets). Pull to W over f372–402. | none | 8 soft key ticks; the kick enters on f360 | The island reads 06:59:5x |
| S03 | 480–720 | W. The island ticks to **07:00:00 on f540**. The schedule switches dark → light: 650 ms wallpaper crossfade, and every pane relights (colour flood, product-driven). | **"Material Glass"** per letter f570–654, held to f702, blur-out by f714 | Bed filter opens across f540–580 | The cursor enters toward the left pill |
| S04 | 720–960 | Macro (C) of the left top-bar pill, then the dock. The cursor sweeps and the **pointer catchlight and bloom** follow it across the bevel. A window dragged behind the dock refracts live through it (`mg-glass`). | "Light follows your cursor" f756–852 | None | The cursor flicks to the island, starting Seam A |

### Seam A1 · f936–1020: 07:00 → 08:30 (light: white pill, black digits) · whoosh take 1

### Act 2: Morning (08:30) · bars 9–20

| # | Frames | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S05 | 960–1200 | P 1.5 on the widget columns. `Super+W` off → on so the rings play their fill: CPU, RAM, **Antigravity quota** (outer weekly ring, pace marker, inner 5 h ring), CPU temperature. The hero weekday and date card and the bell/gear buttons are visible. | "Your day, at a glance" f1000–1090 | 4 pops on the ring fills (f1010/1022/1034/1046) | The cursor goes to the weather pill |
| S06 | 1200–1440 | C on the weather segment. Click f1212 and the **Weather popover** unfolds (hero temperature, high/low, 2×2 metrics, sunrise/sunset/pressure, 3-day forecast). Hard cut f1320: right-click the island, the **Calendar** opens, the chevron steps the month ›, ›, then clicking the title returns to today. | Product text | Clicks ×4 | Keycap |
| S07 | 1440–1680 | Keycap `Super` `R` on f1446. **Spotlight** opens over its 30% scrim. Type `=12*(4+3)` and the inline calculator shows `84` (f1530). Clear, type `files`, the fuzzy results reorder, hover the pin, Enter on f1650. | "Type to launch or calculate" f1460–1560 | Key ticks (2 rotating takes), click on Enter | Files opens |
| S08 | 1680–1920 | W. Files, kitty and Helium (repo page) open with **`mg_open` springs** (0.88 → 1, +22 px, ζ 0.78), 30 f apart. f1830–1900: C on a titlebar as the minimize/maximize/close buttons hover-animate. | "Every window moves on springs" f1700–1810 | Soft whoosh per window (3 takes) | Keycaps |
| S09 | 1920–2160 | Keycaps `Super` `←` f1926, `Super` `→` f1986, `Super` `↑` f2046, `Super` `↓` f2106. The **spring geometry morph** snaps, retargets mid-flight (velocity kept) and maximizes. | Keycaps only | Key-switch press on each keycap | Keycap |
| S10 | 2160–2400 | Keycap `Super` `H` f2166: the window **funnels into the dock** (`mg_minimize`). The dock springs up and the cursor sweep runs the magnification wave (1.22 / 1.08). Right-click an icon: the **dock context menu** opens; flip Auto-Hide, then flip Liquid Glass off (the dock goes flat) and on again (f2300–2370). | Product text | Clicks | Seam B |

### Seam B1 · f2376–2448: 08:30 → 11:10 (in place)

### Act 3: Midday (11:10) · bars 21–32

| # | Frames | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S11 | 2400–2640 | Keycap `Alt` `Tab` held. After 150 ms the **frosted switcher** appears. Five rapid Tabs make the selection plate slide and the card elevation wave ride under it. Release to focus. | none | Key tick per Tab | **Whip** right, f2625–2640 |
| S12 | 2640–3000 | Click the Fedora logo and the **System Menu** opens (About card, 6 actions). Click "Overview" on f2700. In **Overview**, the active window springs into its slot. A `swipe_up` gesture glyph stamps at f2720, labelled "3 fingers". Drag a card onto **+** (f2760–2850): a new workspace is created. C on the top-bar workspace dots as a new dot appears (f2880–2940). | "Drag windows between workspaces" f2780–2880 | Click, whoosh on drop, pop on the new dot | Keycap |
| S13 | 3000–3240 | Keycap `Super` `D` f3006: **Show Desktop** parts the windows down and outward (18 ms stagger) and the widgets stay clear. `Super` `D` again on f3090 springs them back. `Super` `W` on f3150 hides and shows the widgets. | none | Whoosh down, whoosh up (2 takes) | Keycap |
| S14 | 3240–3480 | Keycap `Super` `Shift` `S`: drag the slurp region over Helium (f3260–3320). Keycap `Super` `V` f3360: the **Clipboard** opens with the new screenshot on top (88×50 thumbnail, `PNG · W×H · SIZE`). Type `screen` to filter, then Enter. | "Screenshots land in your clipboard" f3380–3470 | Click; key ticks | Helium |
| S15 | 3480–3660 | Helium asks to share the screen and the **Screen Share picker** opens: a live thumbnail, the `eDP-1` pill, "Built-in Display", resolution and scale. Select, then Share on f3620. | Product text | Click | Cut |
| S16 | 3660–3840 | Macro (C) at bottom centre. The **OSD** in four states, 45 f each: volume meter, screen brightness meter, keyboard backlight meter, **Microphone Off** toggle (red). | Product text | Pop per state (2 rotating takes) | Seam A |

### Seam A2 · f3816–3900: 11:10 → 15:20 · whoosh take 2

### Act 4: Afternoon (15:20) · bars 33–42

| # | Frames | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S17 | 3840–4200 | Macro (C) of the island. The Antigravity symbol and circular progress ring show, and a **peek banner** scrolls down over the clock with a real step and "2/4". Click on f3990: the island **morphs to Mission Control** (26 → target height, radius 13 → 30), and the Agents/Media switcher pill rolls. | "Your agents live in the island" f3870–3970 | Click; pop on the peek | Collapse |
| S18 | 4200–4440 | The island peeks **"Done · ⟨task⟩"** (f4210) and the quota ring ticks down. Two real **toasts** stack in at the top right (f4300, f4360); click one away. | Product text | Pop ×2 | Cursor to the bell |
| S19 | 4440–4680 | Click the desktop bell: the **Notification Center** shows its history. Toggle the DND pill on f4560 and the bell glyph becomes `notifications_off` with a purple dot (C punch on the bell). | "Quiet when you need it" f4580–4670 | Clicks ×2 | Keycap |
| S20 | 4680–5040 | Keycap `Super` f4686: **Control Center**. Hover the account card for 500 ms: the dwell hairline runs, it crossfades to red "Log Out", and the cursor leaves (f4720–4780). Toggles: Wi-Fi off/on, Bluetooth, Focus, **Power Profile** cycling orange → green → neutral (f4800–4900). Wobbly chip. Drag the Sound slider, then the **output selector** expands to the sink list (f4920–4990). Display slider in amber. | Product text | Up to 6 clicks | W |

### Act 5: Evening (17:00) · bars 43–53

| # | Frames | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S21 | 5040–5400 | W. The island goes 16:59:58 → **17:00:00 on f5100**. The schedule switches light → dark: wallpaper crossfade, every pane relights, GTK windows turn dark (`applySystem`), and the glare shifts to the low sunset angle. | "Dark mode, right on time" f5160–5260 | Bed filter closes darker on f5100 | Keycap |
| S22 | 5400–5520 | Keycap ▶ (`KEY_PLAYPAUSE`) drops in on f5420 and **is pressed on f5490**. The desktop holds still. | none | **Riser f5400–5460, then near-silence f5460–5520** | **Iris** from the keycap |
| **S23** | **5520–6360** | **PAYOFF, all at 1.0×.** The iris opens over 9 f. The Now Playing widget fades in (750 ms) and the island switches to album art plus a faux visualizer. **wf-theme recolours everything from the album art** (f5580–5700): dock dots, workspace dot, rings, island accents, Files. The camera follows the colour in two 30 f moves (P on the widgets, P on the dock). Click the island on f5760: **expanded Media**, with the 48-bar CAVA moving to *this soundtrack* and the scrub bar (C 1.6). Next track on f5940: the **second recolour** sweeps the whole desktop (f6000–6060). Pull back to W (f6200–6360). | **"Your music picks the colours"** f6060–6200 ("colours" in the new accent) | **Impact + full drop on f5520** (the song "starts"); bar-line accent on f6000 | Seam A |

### Seam A3 · f6336–6420: 17:00 → 20:00 (dark: black pill, white digits) · whoosh take 3

### Act 6: Night (20:00 → 23:40) · bars 54–70

| # | Frames | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S24 | 6360–6600 | Click the desktop gear (f6400): the **Settings** popover opens and the camera rides it until it fills 86% of the frame height (**object becomes the world**, P 1.25). | none | Click | Tab |
| S25 | 6600–7080 | **Shell & Theme tab:** Liquid Glass off → on, so every pane goes flat and comes back (f6610–6680). Wobbly Windows on, then a hard cut to a Files window wobbling under the drag (f6690–6780). Wallpaper picker set to target Dark, pick another wallpaper, 650 ms crossfade (f6790–6860). **Scheme type** cycles through 4 of the 10 variants, 30 f each, each a live recolour (f6870–6990). Clock "Show seconds" / 12 h with a C punch on the island (f6990–7040). Scroll past the auto-switch times, Dynamic Island, media players and workspace rows (ramp 2.5×). | Product labels | Clicks; pop per scheme | Tab |
| S26 | 7080–7680 | **Liquid Glass tab, the x-ray:** the Dark/Light Glass selector is visible. f7140–7440: macro (C) of one card as `debug.step` goes 0 → 1 → 2 → 3 → 4 → 5 → 9, 42 f each. f7440–7560: drag Dispersion 14 → 50 and the index of refraction 1.96 → 4, the pane bends live, then reset. f7560–7680: scrub the preview hour 0 → 24, and the glare circles the bevel moon → dawn → noon → sunset → moon. | Step names, swapped in place with a blur: "Shape", "Surface normals", "Bezel pull", "Frosted backdrop", "Tone & tint", "Light & reflection", "Liquid Glass". Then **"47 dials, one pane of glass"** f7580–7670 | Soft key tick per step | Tab |
| S27 | 7680–8040 | **Wayfire tab:** raise `[animate]` duration, then open kitty and its spring visibly slows (f7700–7820). Scroll through `[decoration]`, `[blur]`, `[mg-switcher]`, `[expo]`, `[scale]`, `[vswitch]`, `[idle]`, `[input]` (ramp 2.5×). **Lock Screen tab** (f7900–8040): the `general` / `background` / `input-field` rows, with the cursor resting on "Test Lock Screen". | Product labels | Clicks | Seam B |
| S28 | 8040–8400 | (Seam B2 · f8016–8088: 20:00 → 23:40.) Keycap `Super`, then Control Center → Shutdown (f8100). The **5-second countdown** ring drains "5… 4… 3…", and Cancel is clicked at 2 (f8290). Keycap `Super` `L` f8330: the **native lock screen** fades in under moonlight, with the CAVA ring and an Antigravity completion kept while locked. | Product text | Click; the bed thins back to the intro pad | Cut |

### Act 7: Claim and end card · bars 71–78

| # | Frames | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S29 | 8400–8760 | Macro (C) of the same lock clock card bevel as S01, now under cold moon glare (`overrideHour` 23.6). It mirrors frame 0. | **"Glass that keeps time"** per letter f8460, held to f8700 ("time" in accent) | Single pluck on f8460 | Blur swap |
| S30 | 8760–9360 | Ground: the night wallpaper, pre-blurred 10 px with `media-treatment`. A **WebGL port of `liquid_glass.frag`** (dark profile values above) slides in as a pill over the **"Material Glass"** wordmark (Adwaita Sans 800, 560 px wide = 29% of frame width), so the letters refract and fringe through it as it passes. It settles at f8880. "Wayfire · Quickshell · Liquid Glass" wipes in at f8940 (34 px). `github.com/lordofthesticks0/material-glass-wayfire` types in at f9000 (32 px, accent underline). **Hold f9060–9360.** | As listed | Last bar resolves on f9240; 2 s fade | End |

---

## Feature coverage

Every module, plugin and settings tab in `docs/` appears at least once:

| Area | Feature → shot |
|---|---|
| Lock | Native `WlSessionLock` lock screen, CAVA ring, Antigravity status, PAM unlock → S01, S02, S28 |
| Top bar | System Menu S12 · workspace dots S12 · weather pill and popover S06 · Dynamic Island compact S03/S17/S21, peek banners S17/S18, expanded Mission Control S17, expanded Media S23 · tray and status pill S20 |
| Desktop widgets | Hero date S05 · bell → Notification Center S19 · gear → Settings S24 · CPU/RAM/quota/temperature rings S05/S18 · Now Playing with 10-bar CAVA S23 |
| Overlays | Calendar S06 · Spotlight + calculator + pin S07 · Clipboard with image previews S14 · Screen Share picker S15 · OSD (4 modes) S16 · toasts S18 · Control Center (account log-out reveal, toggles, chips, sliders, output selector, mini player, power row) S20/S28 · Power countdown S28 · dock context menu S10 |
| Dock | Auto-hide spring, magnification, running dots, minimize target, Liquid Glass toggle → S10 |
| Compositor plugins | `mg-glass` live refraction S04 · decor titlebar S08 · `mg-animate` open S08, snap/morph S09, minimize S10, Show Desktop S13 · `mg-switcher` S11 · `mg-overview` drag to new workspace S12 · 3-finger gesture S12 · wobbly S25 |
| Theming | Auto schedule S03/S21 · album-art dynamic theme S23 · wallpaper crossfade S03/S21/S25 · scheme types S25 · GTK sync S21 · time-of-day celestial glare S01/S21/S26/S29 · pointer catchlight S04 |
| Settings | Shell & Theme S25 · Liquid Glass (profiles, debug steps, optics, celestial) S26 · Wayfire S27 · Lock Screen S27 |

## Composition plan (for the build, not now)

- **Root:** `video/index.html`, 1920×1080, `data-fps="60"`, `data-duration="156"`, `data-motion-blur="on"`. It holds only scene hosts, footage and audio.
- **Scenes:** `compositions/act1-dawn.html` … `act7-end.html` (one per act, each with its own timeline), plus `compositions/island-seam.html` mounted 5 times with variables (`from`, `to`, `mode`, `kind: grow|inplace`).
- **Shared components:** `keycap`, `title-line`, `step-label` (hand-built; the registry had no keycap, and the gap was reported).
- **Registry items to install:** `slot-machine-roll` (island digits), `zoom-through-transition` (Seam A reference), `cursor-zoom-follow` (camera engine on recordings), `iris-reveal` (S22 → S23), `whip-pan-cut` (S11 → S12), `logo-brand-close` (only its per-letter cascade, for the end-card wordmark). Optional: `before-after-wipe` if S25's glass off/on needs a side-by-side.
- **Footage:** `assets/footage/<id>.mp4`, trimmed with `data-media-start`, `muted` (the music bed is a separate `<audio id="bed">`). SFX sit on one lane, each with an `id`.

## Sound

- **Bed:** 120 BPM warm minimal electronic.
  - **Must also be the track played in the desktop's player during capture**, so every on-screen visualizer (island, widget, lock ring, expanded 48-bar CAVA) moves to the soundtrack the viewer hears.
  - The second song in S23 is the next track in the same player. Use a two-song medley or the track's own B-section.
- **Arc:**
  - Act 1 sparse (pad and plucks).
  - Kick enters at the unlock (f360).
  - Builds through Acts 2–4.
  - Filter darkens at 17:00.
  - Riser f5400–5460, half-second near-silence, **full drop f5520**.
  - Settles in Act 6, back to the intro pad for the lock.
  - Resolves on f9240, 2 s fade.
- **Effects** (each lands 1 frame after its picture, sits 3–6 dB over the bed, at least 2 takes for anything repeated):
  - clicks only on real clicks;
  - soft key ticks on typing and Tab;
  - key-switch press on keycaps;
  - whoosh on island seams and window opens;
  - pop on rings, the new workspace dot, toasts, OSD states and scheme swaps;
  - one riser into the payoff.
- **Levels:** −14 to −16 LUFS, true peak ≤ −1 dBTP, normalised with `npx hyperframes normalize-audio`.
- **Source:** the user's own track first; otherwise the `/media-use` catalog query "warm minimal electronic, felt piano plucks, building to a bright drop, 120 bpm".

## BANNED

Defaults from the HyperFrames list:
- dark void with small floating things;
- glow, bloom, neon, flares, particles;
- purple/blue mesh gradients;
- cream-paper serif look, `01 / 02` labels, monospace caps labels, pill chips;
- everything centred, everything fading up at once;
- text that moves while read or drifts after landing;
- corner labels, frame borders, HUD decoration;
- three cards in a row, KPI grids, a title over a dimmed screenshot;
- the logo docked in a corner.

**Glass cards are allowed only because they are the product's own material, and only as filmed.**

This film also bans:
- **Redrawn or mocked shell UI.** The only drawn things are keycaps, the solid island pill at seams (matched to footage, frame-checked) and the end-card WebGL glass, which is a port of the repo's own shader.
- Device frames, laptop mockups, 3D-tilted screens, a small window floating in an empty frame.
- Speed-ramping any shell animation. Ramps go on typing, cursor travel and scrolling only.
- Features listed as cards, grids or bullet text. Step names swap in place, one at a time.
- Third-party video (YouTube etc.) or other people's artwork in windows; real names, `user@host`, avatars and private notification content (see CAPTURE.md).
- Bouncing keycaps, click rings, breathing or floating loops on titles or UI.
- "Introducing", "unlock", "seamless", "effortless", "supercharge", "in seconds".
- The same whoosh twice in a row, synthesised dings and chimes.

## QA (frames to check after the first render)

| t (s) | Must show |
|---|---|
| 0.0 | Thumbnail: the glass bevel bending the wallpaper with visible RGB fringe and a warm glare stripe. Not black, no text |
| 3.9 | The full lock screen, with the clock and CAVA ring readable at phone width |
| 9.6 | "Material Glass" fully landed in light-mode ink, legible over the light wallpaper, footage not dimmed |
| 16.1 | Seam A1 mid-grow: the pill radius stays h/2, digits mid-roll, no footage jump at the handback (snapshot at 16.4 and 16.6) |
| 25.5 | Spotlight `84` readable (text ≥ 26 px after punch) |
| 47.0 | Overview card mid-drag above the `+` card |
| 61.5 | OSD meter crisp (macro footage, not upscaled) |
| 66.5 | Island peek banner readable |
| 85.0 / 85.4 | Dark flip mid-crossfade, then landed |
| 92.2 | Iris mid-open from the keycap point |
| 96.0 / 100.5 | First and second recolour, with clearly different accents on the dock dots and rings |
| 98.0 | 48-bar CAVA visibly on the beat of the bed (check against `npx hyperframes beats`) |
| 120.5 | Shader debug step 1 (rainbow normals) filling the frame, step name legible |
| 143.0 | Claim landed, "time" in accent |
| 152.0 | End card: wordmark refracted through glass, URL readable, nothing moving |

Plus: `npx hyperframes check --json` clean, a snapshot at the midpoint of every act, 14 title lines each held ≥ 0.5 s + 0.3 s/word, and audio hits measured with `npx hyperframes audio`.

## Open decisions for the user

1. **Music:** your own track (and is it OK to play it in the desktop's player during capture), or one from the catalog?
2. **Clock:** record across a real day (honest, and the 07:00 / 17:00 flips happen for real), or temporarily set the system clock per pass (`timedatectl`)? See CAPTURE.md.
3. **Wallpapers:** use art you have rights to show. The current `unika.png` / `nago.png` and the samurai and cream wallpapers in the existing recordings may be third-party art.
4. **Length:** about 2:36 to cover everything. A 60 s cut would drop S06, S09, S15, S16, S19, S25 and S27.
