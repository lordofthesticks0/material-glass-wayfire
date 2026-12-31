# Material Glass show reel: three storylines

**The one thing:** every surface on this desktop is real, refracting glass, and it changes through your day.
**What a viewer should remember:** "The glass follows the sun, the theme follows the clock, the colours follow the music."
**Spine:** one person's real day on the desktop, from unlocking at dawn to locking at night. The same piece of data travels through it: **the clock in the Dynamic Island.**

Assumptions for all three: 1920×1080, 60 fps (the shell's springs are tuned for 60 Hz, and every source recording is 60 fps), music and sound effects, no voiceover, about 2.5 minutes because the brief is "every widget, every setting".

---

## A. "One Day in Glass" (recommended)

> **Why this one:** it is the only version where the time-based settings (auto light/dark schedule, sun and moon lighting on the glass, colours taken from album art) happen as story events instead of being listed.

- **Device / form:** a moment in someone's day, stretched across a whole day. Mostly one continuous take: the camera never leaves the desktop, and every chapter boundary is the Dynamic Island clock rolling forward to the next hour.
- **What the viewer sees and feels:** a lock screen at dawn, with sunlight catching the glass edge, unlocks into a working day: widgets, windows, agents and notifications. At 17:00 the whole desktop turns to dark mode by itself, and when a song starts, every surface takes its colours from the album art. At night we open the settings, see the glass taken apart layer by layer, and lock the screen again under moonlight.
- **First 2 seconds:** a close-up of the lock screen's glass clock card edge. A highlight moves along the curved edge and turns from cool moon blue to warm dawn amber, the wallpaper bends through it with RGB fringes, then the camera pulls back to the whole lock screen. The timestamp `06:12` is the lock screen's own clock.
- **Beats:** glass at dawn → unlock → 07:00 light mode, name lands → morning desk (widgets, weather, Spotlight, windows, snapping, dock) → midday flow (Alt+Tab, Overview, Show Desktop, clipboard, screen share, OSD) → afternoon (agents in the island, notifications, Focus, Control Center) → 17:00 dark mode → **press play: the music recolours everything** (payoff) → night: Settings, glass x-ray, Wayfire and lock tabs → shutdown countdown cancelled, lock → claim → end card.
- **Look:** the real desktop on its own wallpapers is the world. The one material is the shell's Liquid Glass, filmed, never redrawn. Type is Adwaita Sans Bold with tabular clock numerals. The accent is whatever Material 3 primary colour the desktop has at that moment.
- **Sound:** 120 BPM warm minimal electronic (felt-piano plucks over a light kick). Sparse at dawn, builds through the day, drops almost to silence for half a second before "play", then the full drop arrives as if the song came out of the desktop's media player. Clicks only on real clicks, soft key ticks on typing, rotating whooshes on clock-roll seams, and one riser into the payoff.

## B. "Made of Glass"

- **Device / form:** the glass itself is the explanation, shown as an endless zoom. Each chapter dives into one glass surface and comes out inside the next feature.
- **What the viewer sees and feels:** it opens on an extreme close-up of the shader's debug view (the signed-distance outline, then the surface normals as a rainbow) and builds the real pass order (steps 0 → 1 → 2 → 3 → 4 → 5 → 9) until it becomes the dock. Each later dive goes into a different pane (top bar, island, Control Center, switcher, Overview), and each one opens a group of features. It feels like engineering you can see.
- **First 2 seconds:** shader debug step 0 fills the frame (white outline on a black-to-white distance gradient), and on beat 2 it snaps to step 1 (a hue-mapped normal field).
- **Beats:** shader steps → dock → island → Control Center → windows → Overview → Settings, Liquid Glass tab ("47 dials") → pull all the way out to the whole desktop → end card.
- **Look:** macro optics. Each world is one pane at 2× capture scale, with real chromatic dispersion and Fresnel rims filling the frame, and returns to full-screen desktop between dives.
- **Sound:** 100 BPM glassy minimal techno, a pitched glass "tick" on each shader step (real foley, not synthesised), opening into a full bar when the camera pulls out to the desktop.

## C. "Every Key Does Something" (the bold one)

- **Device / form:** the text carries the argument, cut on the beat. A keyboard is the home stage. Each chord lands as a big keycap, and on the next beat the cut shows what that key does in the real shell.
- **What the viewer sees and feels:** a fast, music-video run through every binding in `wayfire.ini`: `Super+R`, `Super+V`, `Super+N`, `Super`, `Super+D`, `Super+W`, `Alt+Tab`, `` Super+` ``, `Super+←/→/↑`, `Super+H`, `Super+L`, media and brightness keys, plus 3-finger swipes. The settings get a single mouse-driven bridge at the end. It feels quick, funny and confident.
- **First 2 seconds:** a large `Super` keycap is pressed on beat 1, and on beat 2 the Control Center springs open full frame.
- **Beats:** 20+ key/result pairs (one each half-bar, getting faster) → bridge: mouse into Settings (four tabs in four bars) → `Super+L` lock → end card.
- **Look:** keycaps rendered in the shell's own Material 3 tokens (the `surface_container_high` fill colour, Adwaita Sans 600), cut hard against real footage. No glass is drawn.
- **Sound:** 128 BPM punchy electro-funk, a real mechanical key-switch sound on every keycap, and hard cuts on the snare.

---

**Pick:** A is written up in full in [`SPEC.md`](SPEC.md). Switching to B or C only changes the shot list. The capture list in [`CAPTURE.md`](CAPTURE.md) mostly stays the same.
