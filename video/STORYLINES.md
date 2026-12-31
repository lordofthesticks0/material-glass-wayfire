# Material Glass show reel: three storylines

**Picked:** **A ("One Day in Glass")** — locked with resolved 120 BPM HyperFrames catalog music (`bgm_001.wav` + `bgm_002.wav`), zero voiceover, `timedatectl` per-take clock control, casual desktop/wallpapers, and unconstrained runtime (3:12). See [`SPEC.md`](SPEC.md) and [`CAPTURE.md`](CAPTURE.md).

**The one thing:** every surface on this desktop is real, refracting glass, and it changes through your day.
**What a viewer should remember:** "The glass follows the sun, the theme follows the clock, the colours follow the music."
**Spine:** one person's real day on the desktop, from unlocking at dawn to locking at night. The same piece of data travels through it: **the clock in the Dynamic Island.**

Defaults for all three: 1920×1080, 60 fps (the shell's springs are tuned for 60 Hz, and every source recording is 60 fps), catalog music and sound effects, no voiceover, unconstrained length so every widget, plugin, and setting gets breathing room.

---

## A. "One Day in Glass" — **PICKED**

> **Why this one:** it is the only version where the time-based settings (auto light/dark schedule, sun and moon lighting on the glass, colours taken from album art) happen as story events instead of being listed.

- **Device / form:** a moment in someone's day, stretched across a whole day. Mostly one continuous take: the camera never leaves the desktop, and every chapter boundary is the Dynamic Island clock rolling forward to the next hour.
- **What the viewer sees and feels:** a lock screen at dawn, with sunlight catching the curved glass hub, unlocks into a working day: widgets, weather, calendar, Spotlight, springy windows, dock, switcher, Overview, clipboard, screen share, OSD, Antigravity agents, notifications, and Control Center. At 17:00 the whole desktop flips to dark mode by itself, and when music starts, every surface takes its colours from the album art. At night we open Settings across all four tabs (141 live controls), peel the Liquid Glass shader apart layer by layer, cancel a shutdown countdown, and lock the screen again under moonlight.
- **First 2 seconds:** a close-up of the lock screen's unified glass hub (`hubCard`) top-left bevel. A highlight walks along the curve and warms from cool moon blue to dawn amber, the blurred wallpaper bends through it with RGB fringes and curved rim mirroring, then the camera pulls back to the whole lock screen (`06:12`, circular CAVA visualizer, Antigravity status).
- **Beats:** glass at dawn → unlock → 07:00 light mode, name lands → glass physics (pointer catchlight, gel pull, live refraction) → morning desk (widgets, weather, calendar, idle island, Spotlight, windows, snapping, dock) → midday flow (Alt+Tab, System Menu, Overview, Window Spread, Show Desktop, clipboard, screen share, OSD) → afternoon (Antigravity island, toasts, Notification Center, DND, Control Center) → 17:00 dark mode → **press play: the music recolours everything** (payoff) → night: Settings (all 4 tabs, glass styles & x-ray, Wayfire, Lock Screen) → shutdown countdown cancelled, lock → claim → end card.
- **Look:** the real desktop on its own wallpapers (`unika.png` dark, `nago.png` light) is the world. The one material is the shell's Liquid Glass, filmed, never redrawn. Type is Adwaita Sans Bold with tabular clock numerals. The accent is whatever Material 3 primary colour the desktop has at that moment.
- **Sound:** Zero voiceover. Two harmonically matched 120 BPM C-major HyperFrames catalog tracks: `bgm_001.wav` (*upbeat modern electronic, warm synth pads, soft kick/snare, gentle arp*, 58 s) across the day with filter/energy shaping and its natural 8 s fade-out at the end, plus `bgm_002.wav` (*energetic modern electronic pop beat*, 10 s / 4 bars) dropping in on S23's Next Track click. Clicks only on real clicks, soft key ticks on typing, rotating whooshes on clock-roll seams, and one riser into the payoff.

## B. "Made of Glass"

- **Device / form:** the glass itself is the explanation, shown as an endless zoom. Each chapter dives into one glass surface and comes out inside the next feature.
- **What the viewer sees and feels:** it opens on an extreme close-up of the shader's debug view (the signed-distance outline, then the surface normals as a rainbow) and builds the real pass order (steps 0 → 1 → 2 → 3 → 4 → 5 → 9) until it becomes the dock. Each later dive goes into a different pane (top bar, island, Control Center, switcher, Overview), and each one opens a group of features. It feels like engineering you can see.
- **First 2 seconds:** shader debug step 0 fills the frame (white outline on a black-to-white distance gradient), and on beat 2 it snaps to step 1 (a hue-mapped normal field).
- **Beats:** shader steps → dock → island → Control Center → windows → Overview → Settings, Liquid Glass tab ("51 dials") → pull all the way out to the whole desktop → end card.
- **Look:** macro optics. Each world is one pane at 2× capture scale, with real chromatic dispersion and curved rim mirroring filling the frame, and returns to full-screen desktop between dives.
- **Sound:** 100 BPM glassy minimal techno, a pitched glass "tick" on each shader step (real foley, not synthesised), opening into a full bar when the camera pulls out to the desktop.

## C. "Every Key Does Something" (the bold one)

- **Device / form:** the text carries the argument, cut on the beat. A keyboard is the home stage. Each chord lands as a big keycap, and on the next beat the cut shows what that key does in the real shell.
- **What the viewer sees and feels:** a fast, music-video run through every binding in `wayfire.ini`: `Super+R`, `Super+V`, `Super+N`, `Super`, `Super+D`, `Super+W`, `Alt+Tab`, `` Super+` ``, `Super+S`, `Super+←/→/↑/KP*`, `Super+H`, `Super+L`, media and brightness keys, plus 3-finger swipes. The settings get a single mouse-driven bridge at the end. It feels quick, funny and confident.
- **First 2 seconds:** a large `Super` keycap is pressed on beat 1, and on beat 2 the Control Center springs open full frame.
- **Beats:** 20+ key/result pairs (one each half-bar, getting faster) → bridge: mouse into Settings (four tabs in four bars) → `Super+L` lock → end card.
- **Look:** keycaps rendered in the shell's own Material 3 tokens (the `surface_container_high` fill colour, Adwaita Sans 600), cut hard against real footage. No glass is drawn.
- **Sound:** 128 BPM punchy electro-funk, a real mechanical key-switch sound on every keycap, and hard cuts on the snare.
