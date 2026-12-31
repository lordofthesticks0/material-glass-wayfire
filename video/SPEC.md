# SPEC: "One Day in Glass", the Material Glass show reel

Locked brief for Storyline A from [`STORYLINES.md`](STORYLINES.md). This document holds the flow, visual/motion numbers, verified UI details, and frame-by-frame shot list. Recording instructions are in [`CAPTURE.md`](CAPTURE.md).

```text
GOAL:    The viewer finishes thinking "every pane on that desktop is real glass, and it lives through the day
         with me", then opens the repo.
OUTPUT:  HyperFrames, 1920 x 1080, 60 fps (the shell's springs are tuned for 60 Hz; source captures are 60 fps)
TIME:    192 s (3:12) x 60 fps = 11520 frames (length unconstrained so every widget, plugin & setting breathes).
         Locked beat grid: 120.0 BPM -> 30 f/beat, 120 f/bar (2.000 s), 96 bars (3 x 32-bar phrases),
         verified via `npx hyperframes beats --json` on both resolved HyperFrames catalog tracks:
         - `bgm_001.wav` (main bed, 120.0 BPM, 58 s, C major / G pentatonic, exact 8-bar / 16 s seamless cycles + 8 s natural tail)
         - `bgm_002.wav` (S23 Track 2 payoff, 119.8 BPM, 10 s, C major, exact 4-bar / 8 s phrase + 2 s tail)
         Zero voiceover / zero narration.
```

## Locked production decisions

1. **Storyline:** A ("One Day in Glass").
2. **Music (resolved & beat-locked):** Two harmonically matched (C major, 120 BPM) HyperFrames catalog tracks resolved into `video/.media/audio/bgm/`:
   - **Main bed (`bgm_001.wav`, 58 s, 120.0 BPM):** *"upbeat modern electronic, 120 BPM, warm synth pads, soft kick/snare, gentle arp"* (HeyGen track `3e2c582b76a54810aacf599d0982442a`). Three seamless 16 s (8-bar) phrases (`0–48 s`) + natural 8 s resolving tail (`48–56 s`).
   - **Payoff Track 2 (`bgm_002.wav`, 10 s, 119.8 BPM):** *"upbeat modern electronic pop beat, energetic, fast-paced, 120bpm"* (HeyGen track `d6d37c914faf4e36aebaf3b228afc2a5`). Exact 8 s (4-bar) energetic phrase + 2 s decay for S23's Next Track switch.
   Both tracks are queued in `Aeri` during capture (with two contrasting album covers) so every filmed CAVA visualizer dances in lockstep with the final soundtrack.
3. **Voiceover:** **None.** Zero narration, zero TTS — the visuals, sparse on-screen titles, keycaps, catalog music, and foley SFX carry the entire film.
4. **Clock control:** Set system clock forward per take via `timedatectl` (same calendar date, `06:12` → `23:40`; NTP restored after shoot).
5. **Tone & assets:** Casual personal showcase (non-commercial) — keep your real wallpapers (`unika.png` dark, `nago.png` light, plus `cloudberry.png` / `strivemay.png` / `dizzynoth.png` in the picker) and everyday apps.
6. **Length:** Free — 3:12 (192 s, 96 bars at 120 BPM) across 31 shots in 7 acts, giving all 19 modules, 5 custom C++ Wayfire plugins, and all 4 Settings tabs (141 live controls across 23 sections) full room to breathe.
7. **Capture automation (optional):** `computer-use-linux` MCP is verified ready on Wayfire (`uinput` pointer, `wtype`, `wlr-foreign-toplevel`, `grim`, AT-SPI), so most takes can be driven programmatically alongside OBS once ready to capture (only `sudo timedatectl` and PAM unlock stay manual).

---

## Flow

```mermaid
flowchart LR
    A1["Act 1 · Dawn 0–18 s<br/>06:12 lock → unlock → 07:00 light → name → glass physics"] -->|"Seam A1 · grow"| A2["Act 2 · Morning 18–48 s<br/>08:30 widgets, weather, cal, idle island, Spotlight, windows, snap, dock"]
    A2 -->|"Seam B1 · in place"| A3["Act 3 · Midday 48–76 s<br/>11:10 Alt+Tab, System Menu, Overview, Spread, Show Desktop, clip, share, OSD"]
    A3 -->|"Seam A2 · grow"| A4["Act 4 · Afternoon 76–98 s<br/>15:20 Antigravity island, toasts, Notif Center, DND, Control Center"]
    A4 --> A5["Act 5 · Evening 98–122 s<br/>17:00 dark flip → PLAY → music recolours everything (Payoff)"]
    A5 -->|"Seam A3 · grow"| A6["Act 6 · Night 122–176 s<br/>20:00 Settings (4 tabs, 141 dials, shader x-ray) → 23:40 countdown & lock"]
    A6 --> A7["Act 7 · 176–192 s<br/>claim → WebGL glass end card"]
```

| Story beat | Seconds | Share | Job |
|---|---|---|---|
| Hook | 0–8 | 4% | Dawn glare walks across the lock screen's unified glass hub, then PAM unlocks |
| Reveal | 8–12 | 2% | 07:00: auto-schedule switches to light mode, and **Material Glass** lands |
| Proof I (the day) | 12–106 | 49% | Every surface & workflow as verbs: *react, glance, launch, spring, snap, dock, switch, drag, capture, share, delegate, silence, tune, darken* |
| **Payoff** | **106–122** | **8%** | Press play: album art recolours the whole desktop, twice, at 1.0× speed (55–64% in) |
| Proof II (under the hood) | 122–176 | 28% | Settings: all 4 tabs (Shell & Theme, Liquid Glass styles + x-ray + optics + celestial + motion, Wayfire, Lock Screen), then cancelled shutdown countdown and night lock |
| Claim | 176–182 | 3% | "Glass that keeps time" |
| End card | 182–192 | 5% | Wordmark refracted through a WebGL port of `liquid_glass.frag`, repo URL, hold |

There is no fabricated "tension" beat because this is a casual show-off reel. The forward pull comes from the clock: every act advances the hour, and the viewer feels the day moving from dawn to night.

---

## LOOK

**The medium is the product's own Liquid Glass (`bilalgursen/liquid-glass` port), filmed and never redrawn.** Live numbers read from `config/liquid-glass.json`:

- **Dark Glass (`surface.style: "liquid"`):** `squircleSmoothing: 100`, `tintAmount: 0.48`, `bezelWidth: 22 px`, `refraction: 0.8`, `dispersion: 0.28`, `blurRadius: 3 px`, `frostGamma: 0.8`, `saturation: 0.5`, `tint: rgba(24, 28, 38, 0.17)`, `adaptiveScrim: 0.51`, `tone: {lift: 0.118, gain: 0.62, curve: 0.34}`, `shine: 0.41`, `hairline: 0.44`, `rimIntensity: 0.55`, `topReflection: 0.28`, `fresnel: 0.03`, `caustic: 0.08`, `bezelShine: 0.18`, `accentRim: 0.16`, `pointerFollow: 1.0`, `mirror: {enabled: true, line: 1, band: 0.7, reach: 56, gain: 1.8}`, `motion: {bouncy: true, bounceIntensity: 1, pressGlow: true, pressGlowStrength: 1, pressLightStrength: 0.18, pullEnabled: true}`, `shadow: {opacity: 0.22, blur: 24 px, offsetY: 8 px}`.
- **Light Glass (`surface.style: "frosted"`):** `dispersion: 0.06`, `blurRadius: 2 px`, `frostGamma: 1.4`, `saturation: 1.2`, `tint: rgba(255, 255, 255, 0.08)`, `adaptiveScrim: 0.38`, `tone: {lift: 0.39, gain: 0.55, curve: 0.06}`, `shine: 0.26`, `sheen: 0.175`, `hairline: 0.38`, `hairlineCap: 0.3`, `bezelShine: 0.14`, `accentRim: 0.16`, `pressLightStrength: 0.3`, `shadow: {opacity: 0.12, blur: 24 px, offsetY: 8 px}`.
- **Desktop worlds:** the real desktop on your own wallpapers, in two lighting states:
  - Light mode: `wallpaper-light` (`nago.png`).
  - Dark mode: `wallpaper-dark` (`unika.png`), swapping briefly to a second wallpaper (e.g., `cloudberry.png` or `strivemay.png`) in Settings S25.
- **Macro world:** a single pane filmed at native display scale `2.0x` (switchable right in Settings → Wayfire → Display Scale), so bevel refraction, curved rim mirroring, RGB dispersion, and small controls fill the frame natively sharp instead of upscaled (Acts 1, 3, 4, 6, 7).
- **Island world:** the Dynamic Island pill grown to fill the frame at each Seam A. It is solid `#000000` with `#FFFFFF` digits in dark mode, and solid `#FFFFFF` with `#000000` digits in light mode, with a `1 px` mode border. This solid-colour rebuild matches the real island verbatim because `DynamicIslandBar.qml` intentionally uses zero Liquid Glass shader.

**Ink:** the live Material 3 `on_surface` of the footage's mode, sampled from `~/.local/state/material-glass/theme.json` at capture time (currently dark `#e3e2e5`, light `#2a1613`).

**Accent:** the live Material 3 `primary` at that moment (currently dark `#acc9ea`, light `#bc0002`). The accent shifts with wallpapers, scheme variants, and album art—and that shift is part of the story. In graphics, accent is rationed to:
1. one highlighted word in key titles (`"colours"`, `"time"`),
2. the product's own live recolours,
3. the end-card repo URL underline.

**Type:**

| Role | Face, weight, size | Tracking | Notes |
|---|---|---|---|
| Display | Adwaita Sans 700, 68 px (6.3% of height) | −1.5% | One line at a time, at most 6 words, no trailing period |
| Name & claim | Adwaita Sans 800, 112 px (10.4%) | −2.5% | `"Material Glass"`, `"Glass that keeps time"` |
| Island digits | Adwaita Sans 600 | 0 | Tabular numerals (`font-feature-settings: "tnum"`) |
| Shader step names | Adwaita Sans 600, 34 px | 0 | Swapped in place one at a time during S26 x-ray |
| Icons | Material Symbols Rounded | — | Identical font file to the shell |

Copy fonts from `/usr/share/fonts/adwaita-sans-fonts/` and `/usr/share/fonts/material-icons-fonts/` into `video/assets/fonts/` and load via `@font-face`.

**Title legibility over footage:**
- Ink matched to mode, plus `text-shadow: 0 2px 18px rgba(0,0,0,.35)` in dark mode or `rgba(255,255,255,.40)` in light mode.
- Never dim, scrim, or blur the footage behind a title.
- Titles sit in the cleanest third of the wallpaper (default lower-left, x = 144 px, baseline y = 900 px; shifted to lower-right when left widgets or menus occupy the left), strictly inside the 80% title-safe box.

**Keycaps** (the only drawn UI element, for keyboard shortcuts):
- Size: 72 px tall, radius 14 px. Fill: mode `surface_container_high`; border: 1.5 px `outline_variant`.
- Label: Adwaita Sans 600, 32 px. Minimum key width 72 px, 12 px gap between keys in a chord; arrows & media icons use Material Symbols Rounded.
- Shadow: `0 8px 24px rgba(0,0,0,.28)`.
- Placement: horizontally centred over the action, 240 px above the bottom edge (clear of both the Dock and the OSD pill at bottom 92 px).

**Light & depth:**
- No added vignette, grain, bloom, glow, or LUT grade. The lock screen's own subtle contrast vignette is part of the product.
- Post blur is used only on transition wrappers and never remains on screen at rest.

---

## OBJECTS

Everything listed below is real screen footage unless explicitly marked `(drawn)`.

- **The Dynamic Island:** top-centre `26 px` logical (`32.5 px` at 1.25×) solid black/white pill with tabular clock, compact activity slots (Antigravity symbol + morphing breathing working dot / circular progress ring, or album art + faux visualizer), and vertical peek banners. It is the film's visual carrier across every act.
- **The unified Lock Screen (`LockScreen.qml`):** blurred wallpaper with top-left weather pill, top-right Wi-Fi + battery pill, floating hero date + clock (`06:12` / `23:40`), the **unified Liquid Glass Hub (`hubCard`)** stacking the 48-bar Circular M3 CAVA music visualizer over Antigravity agent status, and the bottom password input pill.
- **The glass panes:** transparent top bar with unified left/right `GlassCard` pills, floating auto-hide Dock (`mg-glass` live compositor refraction), bottom-layer Desktop Widgets, all 11 `OverlayHost` popovers, Notification Toasts, and the 4-mode OSD pill. Every glass frame must visibly bend and colour-fringe the wallpaper/windows behind its curved bevel.
- **The windows:** everyday apps — Files (Nautilus), kitty (e.g., `fastfetch` / `btop`), Helium (e.g., repo GitHub page), `Aeri` (music player) — showing custom C++ SSD titlebars (`libmaterial-glass-decor.so`, 34 px, animated hover/press buttons) and GTK live light/dark sync.
- **The cursor:** `Bibata-Modern-Classic` set to `cursor_size = 64` (~6% of 1080p height) so clicks read clearly on a phone screen.
- **Two contrasting album covers:** played in `Aeri` during S23 (one warm-toned cover, one cool-toned cover) so `wf-theme`'s two audio-driven recolours visibly transform the entire desktop.
- **Keycaps `(drawn)`:** physical-looking key chords that depress on the exact frame each shortcut triggers.

---

## MOTION

| Role | Curve | Duration |
|---|---|---|
| Enter (titles, keycaps) | `expo.out` | 30 f (0.50 s) |
| Exit | `power3.in` | 15 f (0.25 s; exits are half the entrance) |
| Camera punch / pull on footage | `power3.inOut` | 30 f; directional motion blur peaks at 15 px full-frame (`data-motion-blur="on"` on root) |
| Colour flood | Product-driven (real 650 ms `WallpaperLayer` crossfade + `wf-theme` relight) | Never faked in post |
| Zoom-through / grow | `power3.in` | 24 f out; `expo.out` 30 f settle |
| HTML springs | Matched to `mg-animate` `mg_open`: damping ratio ζ = 0.78, ω = 23 | Closed-form spring of `t` (deterministic on seek) |

- **Titles:**
  - Standard lines: per word, `blur(6px) → 0` and `opacity 0 → 1` in 8 f, staggered 4 f apart, zero translate.
  - Name (`Material Glass`) & Claim (`Glass that keeps time`): per letter, 6 f apart, `opacity 0.3 → 1` with `4 px → 0` blur.
  - Once landed, a title is **dead still**. Exits with a 12 f blur-out.
  - Minimum hold: `30 f + 18 f × wordCount` (`0.5 s + 0.3 s/word`). Last headline holds ≥ 2.5 s.
- **Keycaps:**
  - Enter: drop 8 px in 12 f (`expo.out`).
  - Action frame: depress 4 px over 3 f, release over 5 f (chords press left-to-right, 3 f apart; zero bounce).
  - Hold 36 f, exit with 10 f blur-out.
- **Camera framings:**
  - **W** = `1.0×` (whole desktop from 1.25-scale capture).
  - **P** = `1.35–1.55×` (one pane/column from 1.25-scale capture).
  - **C** = `1.0–1.5×` crop taken strictly from `2.0×`-scale macro captures so text stays ≥ 26 px and razor-sharp.
  - Camera arrives on the target control first, then holds still while the UI performs its action.
- **Speed:**
  - Every shell animation (`mg-animate`, `mg-overview`, `mg-switcher`, `DynamicIsland` morphs, `WallpaperLayer` crossfades, elastic gel pull) plays at **1.0×**.
  - Only typing, pointer travel across blank space, and long Settings list scrolls may speed-ramp to `1.5–2.5×` (`data-automation` rate lane).
  - The Payoff (S23) runs 100% at **1.0×**.
- **Island seams** (the act-boundary carrier, built with `slot-machine-roll` + `zoom-through-transition`):
  - **Seam A, grow** (at acts 2, 4, 6 — boundaries f1080, f4560, f7320; 84 f total, `N = boundary − 54`):
    1. `N` to `N+24` (24 f): HTML island matched pixel-for-pixel to footage island covers it, footage freezes, pill grows to `1500 × 432 px` (`power3.in`, `radius = h/2`) while outgoing footage blurs to 15 px and fades over 18 f.
    2. `N+24` to `boundary` (30 f): tabular digits slot-roll to the new hour (6 f/step, minutes before hours), **landing dead-on the bar downbeat (`boundary`)**.
    3. `boundary` to `boundary+30` (30 f): pill shrinks back into the incoming footage's island (`expo.out`) while the incoming act sharpens `15 px → 0` underneath.
  - **Seam B, in place** (at act 3 and late act 6 — boundaries f2880, f10080; 72 f total, `N = boundary − 48`):
    1. `N` to `N+18` (18 f): camera punches `1.0 → 1.35` onto top-centre island.
    2. `N+18` to `boundary` (30 f): HTML island digits roll in place at 1.35 scale, **landing on `boundary`**, with a matched hard cut to the incoming footage at 1.35 scale.
    3. `boundary` to `boundary+24` (24 f): camera pulls back `1.35 → 1.0` (`expo.out`).
- **Five transition families across the film** (never two consecutive seams of the same kind):

  | Kind | Where |
  |---|---|
  | Island seams A (grow) & B (in place) | Act boundaries |
  | Real colour floods | Product-driven theme flips at 07:00 (S03), 17:00 (S21), and Track 1 / Track 2 album-art recolours (S23) |
  | Iris from the Play keycap | S22 → S23 payoff reveal (9 f `clip-path: circle()`) |
  | Whip pan | S11 (Alt+Tab) → S12 (System Menu / Overview), 15 f horizontal smear |
  | Object becomes the world | S24 Settings popover opening and expanding to fill 86% of frame height |

---

## SHOTS

60 fps. Reference grid: 120 BPM (120 f = 2.0 s = 1 bar). Framings: **W**, **P**, **C**. Footage ids refer to [`CAPTURE.md`](CAPTURE.md).

### Act 1: Dawn (06:12 → 07:00) · 0–18 s · bars 1–9

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S01 | 0–240 (0–4 s) | **Frame 0 is the thumbnail:** macro (C) of the Lock Screen unified hub (`hubCard`) top-left bevel. Glare warms from moon blue to dawn amber (`overrideHour` 5.6 → 6.4), bending the blurred wallpaper with RGB fringes and curved rim mirroring. f138–198: pull 2.0 → 1.0 blur-swap from macro to full `LockScreen.qml` (`06:12` hero clock, weather + status pills, circular CAVA visualizer around album art, Antigravity agent row). | `"Locked, still listening"` f144–234 | Bed intro: soft pad & first pluck on f0 | Password pill focused |
| S02 | 240–480 (4–8 s) | P 1.4 on the password GlassCard. 8 password dots enter 4 f apart (2× ramp). **Enter lands on f360 (bar 4).** `"Unlocking…"` appears, lock fades out, desktop springs in (unified top-bar pills, Dynamic Island, Desktop Widgets). Pull to W f372–408. | none | 8 soft key ticks; kick enters on f360 | Island ticks `06:59:5x` |
| S03 | 480–720 (8–12 s) | W. Island crosses **07:00:00 on f540**. Auto-schedule switches dark → light: 650 ms `WallpaperLayer` crossfade (`unika.png` → `nago.png`), every pane switches from Dark `liquid` to Light `frosted` glass (product-driven colour flood). | **`"Material Glass"`** per letter f546–618, held to f702, exit f714 | Bed filter opens bright across f540–580 | Cursor glides to top-left pill |
| S04 | 720–1080 (12–18 s) | Macro (C) on light glass physics: cursor sweeps the left top-bar pill and Dock (**pointer light follow** glides across the bevel); click-hold and gently pull a desktop widget card (**Press Internal Glow + Elastic Gel Pull** stretches and releases on a spring); drag a window behind the Dock so live `mg-glass` refracts it in real time. | `"Glass that reacts to touch"` f780–930 | Soft click on gel press | Cursor flicks up to island; Seam A1 starts f1026 |

### Seam A1 · f1026–1110 (17.1–18.5 s): `07:00` → `08:30` (light: white pill, black digits; lands on bar 10 f1080) · whoosh take 1

### Act 2: Morning (08:30) · 18–48 s · bars 10–24

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S05 | 1080–1320 (18–22 s) | P 1.45 across `DesktopWidgets.qml` (after Seam A1 docks at f1110). `Super+W` off → on so the 4 `CircularGauge` rings sweep in: CPU, RAM, **Antigravity Quota** (outer weekly ring + pace tick + concentric 5 h inner ring), CPU Temp (`°C`). Hero weekday/date card and bell/gear buttons visible on left. | `"Your day, at a glance"` f1128–1278 | 4 subtle pops on ring fills | Cursor moves to top-left weather pill |
| S06 | 1320–1680 (22–28 s) | C on top-bar weather pill: click unfolds **WeatherPopover** (hero temp, H/L, 2×2 metrics, sunrise/sunset/pressure, 3-day forecast, f1332–1452). Hard cut f1452: right-click the island → **CalendarNotifPopover** opens, step month › ›, click month header to snap back to today (f1452–1572). Hard cut f1572: left-click the idle island → **Idle Expanded Dynamic Island** morphs open (centered greeting, large tabular clock with seconds, day/date, f1572–1668). | Product text | Clicks ×5 | Keycap |
| S07 | 1680–1920 (28–32 s) | Keycap `Super` `R` on f1686. **SpotlightOverlay** opens over its 30% scrim (quick chips visible). Type `=12*(4+3)` → inline calculator renders `84` (f1760). Clear, type `files` → fuzzy results rank live, hover inline Pin (`keep`) button, Enter on f1890. | `"Launch or calculate in place"` f1710–1860 | Key ticks (2 takes), click on Enter | Files opens |
| S08 | 1920–2160 (32–36 s) | W. Files, kitty (`fastfetch`), and Helium (repo GitHub page) launch with **`mg_open` springs** (0.88 → 1.0, +22 px, ζ 0.78), ~30 f apart. f2060–2148: C macro on a custom C++ SSD titlebar (`libmaterial-glass-decor.so`) as minimize / maximize / close buttons hover-animate and glow. | `"Every window moves on springs"` f1950–2100 | Soft whoosh per window (3 takes) | Keycaps |
| S09 | 2160–2520 (36–42 s) | Keycaps `Super` `←` (f2166), `Super` `→` (f2226 — mid-flight velocity-preserving retarget!), `Super` `KP7` quarter-snap (f2286), `Super` `↑` maximize (f2346), `Super` `↓` restore (f2406). End with `Super` `Alt` `→` / `←` smooth workspace slide (`vswitch`) synced to top-bar workspace dots (f2460–2514). | Keycaps only | Key-switch press per chord | Keycap |
| S10 | 2520–2880 (42–48 s) | Keycap `Super` `H` (f2526): Files **funnels into the floating Dock** (`mg_minimize`). Cursor hits bottom 14 px hot-edge → Dock springs up; slow sweep runs the **magnification wave** (`1.22× / 1.08×`, bounce lift, tooltips, running dots, unpinned divider, Overview & Apps utility icons). Right-click an icon (f2680): **DockContextMenu** opens; flip Auto-Hide, toggle Liquid Glass off (Dock goes flat frosted) and back on (f2730–2814). | Product text | Clicks ×3 | Seam B1 starts f2832 |

### Seam B1 · f2832–2904 (47.2–48.4 s): `08:30` → `11:10` (in place; lands & cuts on bar 25 f2880)

### Act 3: Midday (11:10) · 48–76 s · bars 25–38

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S11 | 2880–3120 (48–52 s) | Keycap `Alt` `Tab` held (f2910). After 150 ms, **`mg-switcher`** frosted floating panel appears over the untouched live desktop. Five rapid Tabs tighten spring stiffness as the M3 accent selection plate and card elevation wave glide across thumbnails. Release focuses target immediately. | none | Rapid key tick per Tab | **Whip** right f3105–3120 |
| S12 | 3120–3600 (52–60 s) | Click the adaptive `FedoraLogo` in the left pill → **SystemMenuPopover** opens (About card + 6 actions, f3132–3210). Click `"Overview"` (also stamp `swipe_up` `"3 fingers"` glyph at f3230): **`mg-overview`** springs the active window into its slot. Drag a window card onto **`+`** in the top workspace strip (f3276–3372) to create a new dynamic workspace; click one card's inline **`×`** button for bouncy card reflow (f3390–3438); C punch on top-bar workspace dots showing the new dot (f3450–3492). Hard cut f3498: Keycap `Super` `S` → **Window Spread (`scale` + `scale-title-filter`)**, type `kit` so only kitty remains highlighted, Enter (f3498–3594). | `"Drag windows between workspaces"` f3270–3408 | Click, whoosh on drop, pop on new dot, key ticks | Keycap |
| S13 | 3600–3840 (60–64 s) | Keycap `Super` `D` (f3606): **`mg-animate` Show Desktop** parts all windows downward and outward (18 ms z-stagger), clearing Desktop Widgets cleanly. Second `Super` `D` (f3702) springs them back in reverse stagger. Quick `Super` `W` (f3774) toggles Desktop Widgets off/on. | none | Whoosh down, whoosh up (2 takes) | Keycap |
| S14 | 3840–4080 (64–68 s) | Keycap `Super` `Shift` `S` (f3846): `wf-screenshot` drags a `slurp` region over Helium. Keycap `Super` `V` (f3924): **ClipboardPopover** opens with the freshly captured screenshot at top (`88×50` thumbnail + `PNG · W×H · SIZE` metadata). Type `screen` to filter live, hover per-item delete, Enter copies and closes. | `"Screenshots land in your clipboard"` f3930–4062 | Shutter click; key ticks | Helium |
| S15 | 4080–4320 (68–72 s) | Helium initiates PipeWire capture → **ScreenSharePicker** (`wf-screencast-picker`) opens with live `grim` display thumbnail, `eDP-1` pill, `"Built-in Display"`, physical resolution + scale metadata. Select card (accent check pops), click `"Share"` (f4272). | Product text | Click ×2 | Cut |
| S16 | 4320–4560 (72–76 s) | Macro (C) at bottom centre. **`OsdOverlay.qml`** cycles all 4 real states, ~48 f each: **Volume** meter, **Screen Brightness** meter, **Keyboard Backlight** meter, and **Microphone Off** compact toggle pill (red `mic_off`). | Product text | Pop per state (2 rotating takes) | Seam A2 starts f4506 |

### Seam A2 · f4506–4590 (75.1–76.5 s): `11:10` → `15:20` (light: white pill, black digits; lands on bar 39 f4560) · whoosh take 2

### Act 4: Afternoon (15:20) · 76–98 s · bars 39–49

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S17 | 4560–4920 (76–82 s) | Macro (C) on the Dynamic Island (after Seam A2 docks at f4590). Antigravity static logo + morphing breathing working dot / circular progress ring visible; a **step peek banner** scrolls down over the clock (`"… · 2/4"`). Click on f4710: island morphs smoothly (`26 px, r=13` → **Antigravity Mission Control**, `r=30`), showing live tasks, progress bar, and the vertical-roll `"Agents"` / `"Media"` switcher pill. Collapse at f4884. | `"Your agents live in the island"` f4602–4758 | Pop on peek; click on expand | Island stays framed |
| S18 | 4920–5160 (82–86 s) | Island scrolls a **`"Done · <thread title>"`** completion peek (f4932) while the desktop Antigravity quota ring updates. Pan/cut to top-right: two real **NotificationToasts** stack in (f5020, f5076); click one away cleanly. | Product text | Pop ×3 | Cursor to desktop bell |
| S19 | 5160–5400 (86–90 s) | Click the desktop bell `GlassCard` → **NotificationsPopover** opens below it with notification history and per-item dismiss. Click **DND** pill on f5268 → bell icon switches to `notifications_off` with a purple dot (C punch on bell, f5310–5382). | `"Quiet when you need it"` f5232–5376 | Clicks ×2 | Keycap |
| S20 | 5400–5880 (90–98 s) | Keycap `Super` (f5406): **ControlCenter** opens top-right. Hover the **Account Card** 500 ms → bottom dwell hairline fills and card crossfades to red `"Log Out"` / `"Click to end session"`, then cursor leaves safely (f5440–5526). Utility bar (battery wattage, Screenshot, Settings) visible. Click **2×2 Quick Toggles**: Wi-Fi, Bluetooth (device label), Focus/DND, **Power Profile** cycling Performance (orange) → Power Saver (green) → Balanced (f5532–5658). Quick chips (Light/Dark, Widgets, Wobbly). Drag Sound `PillSlider`, click **Output Device Selector** to expand live PipeWire sinks list (f5676–5778). Drag amber Display `PillSlider` (f5784–5844). Power row visible at bottom. | Product text | Clean clicks (up to 7, rotated) | Pull to W |

### Act 5: Evening (17:00) · 98–122 s · bars 50–61

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S21 | 5880–6240 (98–104 s) | W (with Files open on left so GTK sync is unmistakable). Island ticks `16:59:58` → **`17:00:00` on f5940**. Auto-schedule flips light → dark: 650 ms `WallpaperLayer` crossfade (`nago.png` → `unika.png`), every pane shifts from Light `frosted` to Dark `liquid` glass, **Files/GTK turns dark live (`applySystem`)**, and celestial glare rotates to the warm sunset angle. | `"Dark mode, right on time"` f6000–6156 | Bed filter closes darker on f5940 | Keycap |
| S22 | 6240–6360 (104–106 s) | Keycap ▶ (`KEY_PLAYPAUSE`) drops in on f6258 and **presses down on f6330**. Desktop holds completely still. | none | **Riser f6240–6300, near-silence f6300–6360** | **Iris** opens from keycap |
| **S23** | **6360–7320 (106–122 s)** | **PAYOFF — 100% at 1.0× speed (8 bars = 2 × 4 bars).** Iris opens over 9 f from the Play keycap on **bar 54 (`f6360`)**. The **Now Playing desktop widget** glides in (`750 ms` fade + `800 ms` slide, 10-bar `cava` spectrum + `MarqueeText`), while the Dynamic Island cross-morphs to album art + faux visualizer and peeks the track title. **`wf-theme` recolours the entire desktop from Track 1's album art** (`f6420–6540`): dock dots, workspace pill, telemetry rings, island accents, Files. Two smooth 30 f camera moves follow the colour (P on widgets `f6510`, P on dock `f6580`). Click island (`f6630`): **Expanded Media** reveals the **48-bar real CAVA visualizer** dancing in lockstep with Track 1 (`bgm_001` bright 16–24 s phrase) + interactive scrub bar (C 1.5, `f6660–6834`). Click **Next Track on bar 58 downbeat (`f6840`)** → Track 2 (`bgm_002`, 4 bars) kicks in while its contrasting album art triggers a **second full-desktop Material 3 recolour** (`f6860–6980`). Pull back to W (`f7110–7230`) showing the whole recoloured desktop alive. | **`"Your music picks the colours"`** f6900–7110 (`"colours"` in the new accent) | **Impact + Track 1 full drop (`bgm_001` @ 16 s) on f6360**; **Track 2 (`bgm_002`) enters dead-on bar 58 f6840** | Seam A3 starts f7266 |

### Seam A3 · f7266–7350 (121.1–122.5 s): `17:00` → `20:00` (dark: black pill, white digits; lands on bar 62 f7320) · whoosh take 3

### Act 6: Night — Under the Hood & Lock (20:00 → 23:40) · 122–176 s · bars 62–88

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S24 | 7320–7560 (122–126 s) | After Seam A3 docks (f7350), click the desktop gear `GlassCard` (f7380): **SettingsPopover** (`720×640`) springs open top-centre and the camera rides it until it fills 86% of frame height (**object becomes the world**, P 1.25). All 4 tabs visible in header (`Shell & Theme`, `Liquid Glass`, `Wayfire`, `Lock Screen`). | none | Click | Tab 1 active |
| S25 | 7560–8280 (126–138 s) | **Tab 1 · Shell & Theme (32 controls, 7 sections):** `Shell & Desktop` — flip **Liquid Glass Shader** off → on (every pane goes flat and snaps back, f7578–7662); flip **Wobbly Windows** on → quick cut dragging Files in jelly wobble (f7668–7770). `Wallpaper` — `Target Mode: Dark Mode`, pick another wallpaper (`cloudberry.png` / `strivemay.png`) for a live 650 ms crossfade, then back to `unika.png` (f7776–7884). `Material 3 Dynamic Theme` — cycle **Scheme Variant** across 4 of the 10 variants (`Vibrant` → `Expressive` → `Fruit Salad` → `Monochrome` → `Content`, ~30 f each, live recolour each time, f7890–8040). `Top Bar Clock` — toggle `Show Seconds` & `12-Hour Clock` with a C inset on the island (f8046–8142). Smooth 2× scroll through `Dynamic Island` (compact activity, peek toggles, hold duration, expanded width), `Music & Media` (Specific/All Apps + live MPRIS player chips), and `Dynamic Workspaces` (min/max spaces, f8148–8274). | Product labels | Clicks; pop per scheme variant | Click Tab 2 |
| S26 | 8280–9240 (138–154 s) | **Tab 2 · Liquid Glass (51 controls, 6 sections + Dark/Light Glass profiles):** show **Dark Glass / Light Glass** toggle at top. **Surface Style** live switch (`Liquid` → `Frosted` → `Clear` → `Hybrid` → `Liquid`, f8320–8470) with macro inset showing the glass transform. **Shader Debug X-Ray** (`Shader Debug Step`, macro C, f8478–8814, ~48 f per step): `0` → `1` → `2` → `3` → `4` → `5` → `9`. **Live optics sliders** (f8820–8946): push `Spectral Dispersion` (`0.28 → 1.0`), `Refraction Pull`, and `Curved Rim Mirroring` so the bevel splits into vivid RGB rainbows, then tap the per-slider reset icon. **`Time-of-Day Celestial Lighting`** (f8952–9090): enable `Lock Manual Hour (Preview)` and scrub `Preview Hour` `0 → 24` — sun/moon glare orbits the bezel through dawn, noon, sunset, and night while dynamic shadow shifts. Brief scroll past **`Bouncy Motion & Press Glow`** (`Bouncy Spring Physics`, `Press Internal Glow`, `Elastic Gel Pull`, f9096–9228). | Step names swapped in place (blur swap): `"Signed distance"`, `"Surface normals"`, `"Bezel pull"`, `"Frosted backdrop"`, `"Tone & tint"`, `"Light & mirror"`, `"Liquid Glass"`. Then **`"51 dials, one pane of glass"`** f9030–9204 | Soft key tick per debug step; clicks | Click Tab 3 |
| S27 | 9240–9720 (154–162 s) | **Tab 3 · Wayfire (40 controls, 6 sections, symlink-safe hot-reload to `wayfire.ini`):** show `Window Decoration ([decoration])` & `Compositor Kawase Blur ([blur])`; in `Animations ([animate])` raise `Animation Duration`, open kitty to watch its spring glide in slow motion, then restore (f9288–9486). Smooth 2× scroll across `Alt+Tab Switcher ([mg-switcher])`, `Display, Overview & Idle` (`Display Scale`, Expo, Scale, Vswitch, Idle), `Input & Touchpad ([input])`, and `"Open Wayfire Config Manager (WCM)"` (f9492–9714). | Product labels | Clicks; slow whoosh on slow kitty open | Click Tab 4 |
| S28 | 9720–10080 (162–168 s) | **Tab 4 · Lock Screen (18 controls, 4 sections):** showcase **`Material Glass Lock Screen & Idle Auto-Lock`** (`Auto-Lock on Idle`, `Auto-Lock Timeout`, `Idle Unlock Grace Period`, `Respect Media / Fullscreen Inhibitors`, and `"Test Material Glass Lock Screen"` button, f9732–9900). Smooth scroll through `Hyprlock Fallback (General)`, `Blurred Screenshot Background`, and `Password Input Field` (`"Test Lock Screen (Hyprlock)"`, f9906–10026). Close Settings. | Product labels | Clicks | Seam B2 starts f10032 |
| *(Seam B2)* | *f10032–10104 (167.2–168.4 s)* | *In-place island roll `20:00` → `23:40` (dark: black pill, white digits; lands & cuts on bar 85 f10080).* | — | — | — |
| S29 | 10080–10560 (168–176 s) | Keycap `Super` (f10110) → Control Center → click red **Shutdown** (f10164). **`PowerCountdownOverlay`** opens: circular arc smoothly drains `5… 4… 3…` — cursor clicks **Cancel** at `2` (f10350). Keycap `Super` `L` (f10404): native **`WlSessionLock`** fades in under moonlight (`23:40`), showing the unified glass hub with the circular CAVA music ring and a persisted Antigravity completion. | Product text | Click; bed thins back to Act 1 intro pad on f10410 | Cut to macro |

### Act 7: Claim & End Card · 176–192 s · bars 89–96

| # | Frames (s) | Hero move | Reads | Sound | Handoff |
|---|---|---|---|---|---|
| S30 | 10560–10920 (176–182 s) | Macro (C) of the exact same Lock Screen `hubCard` top-left bevel as S01, now under cool moonlight glare (`overrideHour = 23.6`), closing the visual circle from frame 0. | **`"Glass that keeps time"`** per letter f10620–10722, held dead still to f10884 (`"time"` in accent), exit f10902 | Single felt-piano pluck on f10620 | Blur swap |
| S31 | 10920–11520 (182–192 s) | Ground: `unika.png` night wallpaper, pre-blurred (`media-treatment`). A **WebGL port of `quickshell/shaders/liquid_glass.frag`** (exact dark `liquid` profile parameters above) slides in as a glass capsule over **`"Material Glass"`** (Adwaita Sans 800, 560 px wide = 29% of frame width), refracting, mirroring, and RGB-fringing the letters as it passes, settling at f11040. `"Wayfire · Quickshell · Liquid Glass"` wipes in at f11100 (34 px). `github.com/lordofthesticks0/material-glass-wayfire` types in at f11160 (32 px, accent underline). **Dead-still hold f11220–11520 (5.0 s).** | As listed | Last bar resolves on f11400; 2 s fade to silence | End |

---

## Complete feature coverage matrix

Every module, component, C++ Wayfire plugin, helper CLI, and Settings section in the repo appears on screen:

| Layer | Feature → shot |
|---|---|
| **Lock Screen & Idle** | Native `WlSessionLock` (`LockScreen.qml`), unified `hubCard` (48-bar `CircularAudioVisualizer` + persistent lock-scoped Antigravity status), weather & status pills, PAM unlock, Idle Auto-Lock & grace period settings → S01, S02, S28, S29, S30 |
| **Top Bar** | Transparent bar (`34 px`), unified left/right `GlassCard` pills, `FedoraLogo` → System Menu (S12), dynamic workspace dots (S09, S12), Weather pill & `WeatherPopover` (S06), System Tray & Control Center status pill (S20) |
| **Dynamic Island** | Compact clock + activity slots (S03, S17, S21, S23), Idle expanded greeting + seconds clock (S06), Antigravity breathing dot / progress ring + step & completion peek banners + expanded Mission Control + Agents/Media vertical-roll switcher (S17, S18), Media album art + faux visualizer + expanded 48-bar CAVA + scrub bar (S23) |
| **Desktop Widgets** | Hero weekday/date card (S05), Notifications bell + unread/DND dot → `NotificationsPopover` (S19), Settings gear → `SettingsPopover` (S24), 4 `CircularGauge` rings — CPU, RAM, dual-ring Antigravity Quota with pace marker, CPU temp (S05, S18), auto-appearing Now Playing card with `MarqueeText` + 10-bar CAVA (S23) |
| **Overlays & Popovers** | `CalendarNotifPopover` (S06), `SpotlightOverlay` + inline calculator + quick chips + pin (S07), `DockContextMenu` (S10), `SystemMenuPopover` (S12), `ClipboardPopover` + `cliphist` image thumbnails + search (S14), `ScreenSharePicker` + `grim` display thumbnail (S15), `OsdOverlay` all 4 modes (S16), `NotificationToasts` (S18), `NotificationsPopover` + DND (S19), `ControlCenter` (account 500 ms dwell log-out reveal, utility bar, 2×2 toggles, power profiles, 3 quick chips, Sound + PipeWire sink selector, Display slider, power row, S20), `PowerCountdownOverlay` (S29) |
| **Dock** | Auto-hide 14 px hot-edge + spring slide, magnification wave (`1.22× / 1.08×`), running dots, tooltips, unpinned windows, Overview & Apps utility buttons, minimize target, context menu → S04, S10 |
| **Custom C++ Wayfire Plugins** | `mg-glass` live compositor refraction (S04), `material-glass-decor` SSD titlebar & hover buttons (S08), `mg-animate` open/close springs (S08), geometry morph snap/retarget/maximize (S09), dock minimize funnel (S10), staggered Show Desktop sweep (S13), `mg-switcher` rapid-Tab frosted overlay (S11), `mg-overview` spring slot + drag to `+` + inline `×` close reflow (S12) |
| **Wayfire Built-ins & CLIs** | `vswitch` workspace slide (S09), `scale` + `scale-title-filter` Window Spread (S12), `wf-touchpad-gestures` 3-finger swipe hint (S12), `wf-screenshot` `slurp` area capture (S14), `wf-screencast-picker` portal chooser (S15), `wobbly` windows (S25), `wf-wallpaper` 650 ms crossfade (S03, S21, S25), `wf-theme` (`matugen`) dynamic system-wide M3 theming (S03, S21, S23, S25) |
| **Liquid Glass Shader** | Dark `liquid` & Light `frosted` global profiles, 4 Surface Styles (`Liquid`/`Frosted`/`Clear`/`Hybrid`), `debug.step` 0–5 & 9 x-ray, `Spectral Dispersion` & `Refraction Pull`, `Curved Rim Mirroring`, `Time-of-Day Celestial Lighting` (0–24 h scrub & dynamic shadows), `Pointer Light Follow`, `Bouncy Motion`, `Press Internal Glow`, `Elastic Gel Pull` → S01, S04, S26, S30, S31 |
| **Settings (all 4 tabs, 141 controls)** | Tab 1 `Shell & Theme` (32 controls, 7 sections, S25) · Tab 2 `Liquid Glass` (51 controls, 6 sections, S26) · Tab 3 `Wayfire` (40 controls, 6 sections, S27) · Tab 4 `Lock Screen` (18 controls, 4 sections, S28) |

---

## Composition plan (for the build phase)

- **Root:** `video/index.html`, `1920×1080`, `data-fps="60"`, `data-duration="192"` (96 bars at 120.0 BPM), `data-motion-blur="on"`. Holds only scene hosts, footage, and audio.
- **Scenes:** `compositions/act1-dawn.html` … `compositions/act7-end.html` (one per act, each registering its own paused GSAP timeline), plus `compositions/island-seam.html` mounted 5 times with `data-variable-values` (`from`, `to`, `mode`, `kind: grow|inplace`).
- **Custom reusable components:** `keycap`, `title-line`, `step-label` (hand-built; keycap gap was logged with HyperFrames).
- **Registry items to install:** `slot-machine-roll` (island digits), `zoom-through-transition` (Seam A), `cursor-zoom-follow` (auto-zoom camera wrapper on screen recordings), `iris-reveal` (S22 → S23), `whip-pan-cut` (S11 → S12), `logo-brand-close` (end-card wordmark per-letter cascade).
- **Footage & audio:** `assets/footage/<id>.mp4` trimmed via `data-media-start`, `muted`; master arranged music bed (built from `.media/audio/bgm/bgm_001.wav` + `bgm_002.wav`) on `<audio id="bed">`; SFX on one dedicated audio lane, each with a unique `id`. No voiceover track.

---

## Sound

- **No voiceover (hard rule):** Zero narration, zero TTS, zero dialogue. Because there is no spoken bed to duck under, the music plays at full musical presence (`BGM_SILENT_VOLUME`, ~0.9 pre-normalization) with crisp foley SFX layered 3–6 dB above it.
- **Resolved HyperFrames catalog music** (in `video/.media/audio/bgm/`, both verified at 120 BPM & C major):
  - **`bgm_001.wav`** (`58.0 s`, `120.0 BPM`, beats every `0.500 s`, HeyGen `3e2c582b76a54810aacf599d0982442a`): *"upbeat modern electronic, 120 BPM, warm synth pads, soft kick/snare, gentle arp"*. Three seamless 16 s (8-bar) cycles (`0–16 s` intro groove, `16–32 s` brighter full layer, `32–48 s` sustained peak) + natural 8 s resolving tail (`48–56 s`).
  - **`bgm_002.wav`** (`10.0 s`, `119.8 BPM`, HeyGen `d6d37c914faf4e36aebaf3b228afc2a5`): *"upbeat modern electronic pop beat, energetic, fast-paced, 120bpm"*. Exact 8 s (4-bar) phrase (`0–8 s`) + natural 2 s decay (`8–10 s`).
  - **Pre-capture playback in `Aeri`:** Queue `bgm_001` as Track 1 (warm album cover) and `bgm_002` as Track 2 (cool album cover) in `Aeri` during capture so every filmed CAVA ring/bar dances to the exact track the viewer hears.
- **192 s (96-bar) musical arrangement (all edits on exact 120 BPM bar boundaries):**

  | Section | Time (bars) | Source & treatment |
  |---|---|---|
  | Act 1 Dawn (`06:12`) | `0–6 s` (bars 1–3) | `bgm_001` `0–6 s`, warm 650 Hz low-pass filter (muted pad/pulse before unlock) |
  | Unlock & 07:00 Light | `6–18 s` (bars 4–9) | `bgm_001` `6–18 s`, filter sweeps open on `f360` (unlock Enter) and fully bright at `f540` (`07:00`) |
  | Acts 2–4 Working Day | `18–98 s` (bars 10–49) | `bgm_001` seamless 16 s cycles (`16–48 s` → `0–48 s` on exact 8-bar downbeats), open full mix |
  | Act 5 17:00 Dark Flip | `98–104 s` (bars 50–52) | `bgm_001` `0–6 s`, filter dips warm/dark on `f5940` (`17:00:00`) |
  | S22 Play Beat | `104–106 s` (bars 53) | 1 s upward riser (`f6240–6300`) into 1 s near-silence (`f6300–6360`) |
  | **S23 Payoff · Track 1** | **`106–114 s` (bars 54–57)** | **Impact + `bgm_001` bright `16–24 s` phrase at full presence (+1 dB lift)** |
  | **S23 Payoff · Track 2** | **`114–122 s` (bars 58–61)** | **`bgm_002` `0–8 s` dead-on bar 58 (`f6840`) on Next Track click; natural `8–10 s` tail decays across Seam A3** |
  | Act 6 Night Settings | `122–173.5 s` (bars 62–87) | `bgm_001` seamless cycles (`0–48 s` + `0–3.5 s`), calm 2.2 kHz warmth, stripping to 700 Hz pad on `Super+L` lock (`f10410`) |
  | Act 7 Claim & End Card | `173.5–192 s` (bars 88–96) | `bgm_001` `38–48 s` (gentle filtered bed into `"Glass that keeps time"`) → **`48–56 s` natural resolving fade-out (`184–192 s`)** to clean silence |

- **Sound effects** (resolved from HyperFrames / Openverse via `media-use`, each placed 1 frame after its visual onset, 3–6 dB above the bed, ≥ 2 rotating takes for anything repeated):
  - subtle mouse clicks on real clicks;
  - soft key ticks on typing, Tab cycling, and shader debug steps;
  - crisp key-switch press on keycap chords;
  - rotating whooshes on Seam A clock rolls, window opens, and Show Desktop sweeps;
  - soft pops on telemetry rings, new workspace dot, island peeks, toasts, OSD states, and scheme swaps;
  - one riser into impact for the S23 payoff.
- **Levels:** −14 to −16 LUFS, true peak ≤ −1 dBTP (`npx hyperframes normalize-audio`), verified with `npx hyperframes audio <video> --json`.

---

## BANNED

HyperFrames anti-slop defaults:
- dark void with small floating things;
- glow, bloom, neon, lens flares, floating particles;
- purple/blue mesh gradients;
- cream-paper serif look, `01 / 02` labels, small monospace caps labels, pill chips;
- everything centred, everything fading up at once;
- text that moves while read or drifts after landing;
- corner labels, frame borders, corner brackets, decorative HUD readouts;
- three cards in a row, KPI grids, a title over a dimmed screenshot;
- the logo docked in a corner.

**Glass cards are allowed only because they are the product's own material, and only as real filmed UI (plus the faithful `liquid_glass.frag` WebGL port on the end card).**

Film-specific bans:
- **Voiceover, narration, or TTS of any kind.** Only music, foley SFX, real UI, keycaps, and sparse on-screen titles.
- **Redrawn or mocked shell UI.** Only keycaps, the solid black/white island pill during clock-roll seams (pixel-matched to footage), and the end-card WebGL `liquid_glass.frag` lens are rendered in HTML/WebGL.
- Device frames, laptop mockups, 3D-tilted monitors, or small windows floating in an empty void.
- Speed-ramping any shell spring, morph, or crossfade (ramps belong strictly on typing, blank cursor travel, and long Settings scrolls).
- Feature lists as bullet slides or card grids (shader step names swap in place, one at a time).
- Bouncing keycaps, animated click rings, or idle breathing/floating loops on titles or UI.
- Cliché copy: `"Introducing"`, `"unlock"`, `"seamless"`, `"effortless"`, `"supercharge"`, `"game-changer"`, `"in seconds"`.
- Repeating the exact same whoosh sample back-to-back, or synthesised dings/chimes.

---

## QA checklist (frames to inspect after first render)

| t (s) | Must show |
|---|---|
| 0.0 | Thumbnail: Lock Screen `hubCard` top-left bevel bending the blurred wallpaper with RGB dispersion, curved rim mirror, and warm dawn glare. Not black, no text |
| 3.6 | Full native `LockScreen.qml` (`06:12`, circular CAVA ring, Antigravity row) legible at phone width |
| 10.5 | `"Material Glass"` fully landed in light-mode ink over `nago.png`, footage undimmed |
| 14.5 | Press Internal Glow + Elastic Gel Pull visibly stretching a glass card |
| 17.7 | Seam A1 mid-grow: pill radius stays `h/2`, digits mid-roll; check 18.0 & 18.6 for zero jump at handback |
| 29.5 | Spotlight calculator `84` crisp and ≥ 26 px after punch |
| 55.5 | Overview card mid-drag over the `+` workspace card |
| 73.5 | OSD meter crisp (2.0× macro capture, zero upscale softness) |
| 78.0 | Island Antigravity peek banner readable |
| 99.0 / 99.6 | 17:00 dark flip mid-crossfade, then fully landed with dark GTK Files window |
| 106.1 | Iris mid-open from the Play keycap origin |
| 108.5 / 115.0 | Track 1 (`bgm_001`) and Track 2 (`bgm_002`, bar 58 = 114.0 s) album-art recolours clearly showing two different M3 accents on dock dots, rings, and Files |
| 112.5 | Expanded Media 48-bar CAVA visibly locked to the soundtrack beat (`npx hyperframes beats`) |
| 142.5 | Shader debug step 1 (rainbow surface normals) filling the frame, `"Surface normals"` legible |
| 150.5 | Preview Hour scrub visibly rotating glare around the bevel |
| 171.5 | PowerCountdownOverlay draining at `3` / `2` right before Cancel |
| 179.0 | Claim `"Glass that keeps time"` dead still, `"time"` in accent |
| 188.0 | End card: `"Material Glass"` refracted through WebGL `liquid_glass.frag`, repo URL crisp, dead still |

Plus: `npx hyperframes check --json` zero errors, midpoint snapshot of every act, all 14 title lines verified ≥ `0.5 s + 0.3 s/word`, and rendered audio verified via `npx hyperframes audio`.
