# Visual & Technical Review — "One Day in Glass"

Project: `video/` (1920×1080, 60 fps, 192 s = 11,520 frames, 96 bars at 120.0 BPM, zero voiceover).

## 1. Creative calls & unbuilt storylines

- **Built storyline:** Storyline **A ("One Day in Glass")** — one continuous day on the live `material-glass` Wayfire + Quickshell desktop from dawn (`06:12`) to moonlight (`23:40`), using the Dynamic Island clock rolling forward on exact 120 BPM bar downbeats as the chapter carrier.
- **Unbuilt storylines:** Storyline **B ("Made of Glass")** (pure optical macro zoom dives starting from shader debug steps) and Storyline **C ("Every Key Does Something")** (fast keybind montage at 128 BPM) from [`STORYLINES.md`](STORYLINES.md) were not built.
- **Real footage contract:** All 29 desktop clips in `video/assets/footage/` are genuine 60 fps `1920×1080` `wf-recorder` captures from the live Wayfire session (`1.25×` normal passes and `2.0×` native macro passes, cursor size `64`). Lock screen passes (`lock-macro-dawn`, `lock-dawn`, `power-lock`, `lock-macro-night`) were captured using a standalone fullscreen Quickshell preview of the exact `LockScreen.qml` QML/shader tree so the machine was never locked unattended.
- **Soundtrack & Payoff:** Two harmonically matched 120 BPM C-major HyperFrames catalog tracks (`bgm_001.wav` main bed + `bgm_002.wav` S23 Track 2) were arranged on exact bar boundaries (`assets/audio/bed-master.wav`) and played live through PipeWire + MPRIS2 during capture so both the 10-bar and 48-bar CAVA visualizers move to the real soundtrack. Zero voiceover.
- **End card:** Ported `quickshell/shaders/liquid_glass.frag` faithfully to WebGL2 (`assets/endcard-glass.js`) with the live dark `liquid` profile parameters (`config/liquid-glass.json`) gliding over `"Material Glass"`.

## 2. Measured & visually inspected

- **`npx hyperframes check --json` (latest run `df6235ef`):**
  - `ok: true`
  - `lint`: `0 errors`, `2 warnings` (soft file-size hints on `act2-morning.html` 311 lines and `act3-midday.html` 334 lines)
  - `runtime`: `0 errors`, `0 warnings`
  - `layout`: `0 errors`, `0 warnings`
  - `contrast`: `0 errors`, `0 warnings` (WCAG AA green across all sampled frames)
  - `craft`: `0 errors`, `0 warnings` across 599 sampled frames
  - `audio`: `0 errors`, `0 warnings`
- **Visual inspection (`snapshot --review` + 18 QA frames + 12 post-fix verification frames):**
  - Inspected `review-beats.jpg`, `review-phone.jpg` (360 px phone width), `review-seam-01.jpg`, `review-seam-05.jpg`, and full QA contact sheets.
  - **P0/P1 defects caught and fixed in the review pass:**
    1. Multi-mount flattening caused `act2..act6` dynamic overlays to target `act1`'s `.mg-stage` → fixed by giving every act a unique stage ID (`#a1-stage`..`#a6-stage`) and consolidating all 5 seams into `compositions/island-seams.html`. Verified titles (`"Drag windows between workspaces"`, `"Your music picks the colours"`, `"Surface normals"`) and keycaps (`Super+R`) all render crisply in their own scenes.
    2. Light-mode titles over `nago.png`'s dark lower crimson/indigo band hit `2.89:1` contrast → switched light-mode overlay ink to crisp white with subtle soft dark drop shadow (`contrast`: 0 warnings, legible at 360 px).
    3. S23 Payoff pan (`111.5–116.5 s`) shifted Expanded Media off-center → recentered `#a5-cam-s23` (`transform-origin: 50% 22%`) so Track 2 `"Refraction"` + 48-bar CAVA sit dead-center.
    4. S31 WebGL capsule (`720×184`) clipped tightly around `"Material Glass"` → widened to `880×204` (`r = 102`) with balanced vertical spacing above the subtitle and repo URL.
    5. `power-lock.mp4` initially missed the Shut Down button when Now Playing shifted Control Center height → re-shot cleanly with live `PowerCountdownOverlay` (`5… 4… 3…` → Cancel) transitioning into `23:40` moonlight Lock Screen.
- **Unchecked until delivery render:**
  - **Rendered audio (`npx hyperframes audio <out.mp4> --json`) is unmeasured** because no MP4 delivery render has been run yet (stopping at live preview for user approval). Source `bed-master.wav` was checked (`duration: 192.0 s`, peak `106.028 s` on bar 54 Payoff drop, clean tail to `-111 dBFS`) and normalized with `normalize-audio`.

## 3. Weakest shot & future polish

- **Weakest shot:** `S11` opening frame (`48.3 s`, `act3-midday.html`) shows ~0.35 s of Helium loading its dark page right before `mg-switcher` springs in at `48.6 s`. With another pass, starting `v-alttab` ~0.4 s later (`data-media-start="0.75"`) or capturing with the GitHub page already painted would make frame 1 of Act 3 pop immediately.
- **Secondary polish:** `S30` (`179 s`) slightly clips the top of `"Thursday, December 31"` on the macro bevel zoom — widening `scale` slightly to `1.62` or framing slightly lower would hide the date cleanly and put 100% focus on `23:40` + the moonlight bevel.

## 4. Warnings kept on purpose

- `composition_file_too_large` on `compositions/act2-morning.html` (311 lines) and `compositions/act3-midday.html` (334 lines): kept as one file per act to preserve the 1:1 seven-act composition layout from `SPEC.md` so timeline lanes in the HyperFrames editor stay clean and intuitive.
