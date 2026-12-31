# CAPTURE: what to record for "One Day in Glass"

Everything that claims to be the shell is a real screen recording. This file is the list. Footage ids map to the shots in [`SPEC.md`](SPEC.md).

## 1. Rig, set once

| Setting | Value | Why |
|---|---|---|
| Recorder | OBS (installed) or `wf-recorder -r 60 -c libx264 -p crf=12 -p preset=veryfast` | 60 fps and near-lossless, so punch-ins hold up |
| Resolution | 1920×1080 at 60 Hz (eDP-1 native) | Matches the output |
| Normal passes | `[output:eDP-1] scale = 1.25` (current) | W and P framings |
| **Macro passes** | `[output:eDP-1] scale = 2.0` | The UI renders natively 1.6× larger, so C framings are sharp instead of upscaled |
| Cursor | `[input] cursor_size = 64` (currently 24) | 6% of frame height, so clicks read on a phone |
| Audio | Record silent. Play the **film's own music track** in the allowed player (`media.allowedPlayers`, currently `Aeri`) during every pass where media is visible | Visualizers then move to the soundtrack |
| Identity | Set a neutral display name and avatar, or use a demo user. `user@host` appears in System Menu and Control Center | Privacy |
| Windows | Files, kitty (with a short neutral command such as `fastfetch` or `btop`), Helium on `github.com/lordofthesticks0/material-glass-wayfire` | No third-party video or art |
| Notifications | Real ones from apps on the system (e.g. Antigravity finishing a task, a download finishing), with no private text | Toasts and history |

> [!CAUTION]
> `config/wayfire.ini` is the tracked file, symlinked into `~/.config`. Scale and cursor edits (and `[animate]` duration changes made through Settings) write straight into the repo. Run `git stash` or `git diff config/wayfire.ini` and revert after the shoot. Do the same for `liquid-glass.json` (`overrideHour`, `debug.step`, dispersion) and `shell.json` (schedule times).

## 2. Controlling time

The story needs the island clock and the glass lighting to show 06:12, 07:00, 08:30, 11:10, 15:20, 17:00, 20:00 and 23:40. Pick one approach:

- **A. Real day (recommended).** Record each act at its real hour, with `lighting.timeOfDay.overrideHour = -1` so the glare follows the live clock, and `theme.autoSchedule` at `07:00` / `17:00` so both flips happen for real. Start the S03 and S21 passes about 30 s before the flip.
- **B. Set the clock per pass.** `sudo timedatectl set-ntp false && sudo timedatectl set-time "HH:MM:SS"` before each pass, then `sudo timedatectl set-ntp true` at the end. The glare follows automatically. This changes the system clock, so it is your call.
- For the dawn and night macros (S01, S29), set `overrideHour` explicitly (sweep 5.6 → 6.4 for S01, hold 23.6 for S29) using the Settings → Liquid Glass preview-hour slider while recording.

## 3. Shot list

Record each item as its own file `video/assets/footage/<id>.mp4`. Durations include about 2 s of handle at each end.

| id | For | Scale | Mode | Record (in order) | Length |
|---|---|---|---|---|---|
| `lock-macro-dawn` | S01 | 2.0 | dark | Lock screen (`Super+L`), cursor parked off-screen, sweep the preview hour from 5.6 to 6.4 over about 6 s (set it before locking, or bind `overrideHour` changes to a script). Frame the clock card's top-left bevel | 10 s |
| `lock-dawn` | S01–S02 | 1.25 | dark | Lock screen at 06:12 with music playing (CAVA ring) and an agent running. Type the password slowly, press Enter, let the desktop settle | 15 s |
| `flip-0700` | S03 | 1.25 | dark → light | Clean desktop, no windows, widgets on, about 30 s before 07:00. Let the schedule flip | 40 s |
| `pointer-macro` | S04 | 2.0 | light | Slow cursor sweeps across the left top-bar pill, then the dock (auto-hide off), then drag a window behind the dock | 15 s |
| `widgets` | S05 | 1.25 | light | `Super+W` off, wait 1 s, `Super+W` on (ring fill). No media playing | 8 s |
| `weather-cal` | S06 | 1.25 | light | Click the weather segment, wait, close. Right-click the island, chevron › twice, click the month title | 15 s |
| `spotlight` | S07 | 1.25 | light | `Super+R`, type `=12*(4+3)`, pause, select all, type `files`, hover the pin, Enter | 15 s |
| `windows-open` | S08 | 1.25 | light | Launch Files, kitty and Helium from the dock about 0.5 s apart. Then hover the minimize, maximize and close buttons of one titlebar | 12 s |
| `snap` | S09 | 1.25 | light | `Super+←`, `Super+→` (quickly, mid-flight), `Super+↑`, `Super+↓` | 8 s |
| `minimize-dock` | S10 | 1.25 | light | `Super+H` on Files. Sweep the cursor along the dock. Right-click an icon, toggle Auto-Hide, toggle Liquid Glass off, then on | 15 s |
| `alttab` | S11 | 1.25 | light | 4–5 windows open. Hold `Alt`, press Tab 5 times quickly, release | 6 s |
| `overview` | S12 | 1.25 | light | Click the Fedora logo, click "Overview", drag a window card onto `+`, release, wait, click empty space to exit. Also one 3-finger swipe up for a gesture alternative | 20 s |
| `showdesk` | S13 | 1.25 | light | `Super+D`, wait 1 s, `Super+D`, then `Super+W` twice | 10 s |
| `shot-clip` | S14 | 1.25 | light | `Super+Shift+S`, drag a region over Helium. `Super+V`, type `screen`, Enter | 15 s |
| `screenshare` | S15 | 1.25 | light | In Helium, open a WebRTC `getDisplayMedia` test page (e.g. webrtc.github.io/samples, "getDisplayMedia"), click start, select the display, Share | 12 s |
| `osd-macro` | S16 | 2.0 | light | Volume up ×3, brightness down ×2, keyboard backlight up, `Fn+F4` mic mute | 10 s |
| `island-agents-macro` | S17–S18 | 2.0 | light | During a real Antigravity task with several steps: catch a step peek, click the island (Mission Control), collapse, then catch the "Done" peek | 60 s+ (trim) |
| `toasts` | S18 | 1.25 | light | Two real notifications arriving; click one | 10 s |
| `notif-dnd` | S19 | 1.25 | light | Click the desktop bell, scroll the history, toggle DND, close | 10 s |
| `control` | S20 | 1.25 | light | Tap `Super`. Hover the account card for about 1 s and move away. Wi-Fi off/on, Bluetooth, Focus, Power Profile ×3, Wobbly chip, drag Sound, open the output selector, drag Display | 25 s |
| `flip-1700` | S21 | 1.25 | light → dark | Files open (to show GTK sync), widgets on, about 30 s before 17:00 | 40 s |
| `play-recolor` | S22–S23 | 1.25 | dark | Player loaded but paused, `dynamicFromAudio: true`. Press the Play key, wait for the recolour, click the island (expanded Media), wait, click Next, wait for the second recolour, collapse | 40 s |
| `settings-shell` | S24–S25 | 1.25 | dark | Click the gear. Shell & Theme: Liquid Glass off/on, Wobbly on, (then cut) drag Files to wobble, wallpaper picker set to Dark and swap, scheme type ×4 (wait for each recolour), toggle clock seconds, scroll to the bottom | 60 s |
| `settings-glass` | S26 | 1.25 | dark | Liquid Glass tab: show the profile selector, drag Dispersion and IOR up and reset, scrub the preview hour 0 → 24 | 30 s |
| `glass-steps-macro` | S26 | 2.0 | dark | Frame one card (Control Center open, or a widget). Set `debug.step` to 0, 1, 2, 3, 4, 5, 9, holding each for about 1.5 s (Settings slider or by editing `liquid-glass.json`, which hot-reloads in 60 ms) | 15 s |
| `settings-wf-lock` | S27 | 1.25 | dark | Wayfire tab: raise `[animate]` duration, open kitty, scroll all sections. Lock Screen tab: scroll and hover "Test Lock Screen". **Restore the duration afterwards** | 30 s |
| `power-lock` | S28 | 1.25 | dark | Tap `Super`, click Shutdown, **Cancel at 2**, then `Super+L`, with music playing and one agent completion kept | 15 s |
| `lock-macro-night` | S29 | 2.0 | dark | Same framing as `lock-macro-dawn`, preview hour 23.6, held | 10 s |
| `endcard-wall` | S30 | still | dark | The dark wallpaper file itself (copy into `assets/`), plus the `liquid-glass.json` dark values for the WebGL glass | — |

## 4. Existing recordings in `~/Videos` (fallbacks only)

| File | Has | Problem |
|---|---|---|
| `2026-12-29 15-44-45.mp4` (36 s) | Light mode, island peek "2/4", Control Center, expanded Media, Alt+Tab switcher | Third-party wallpaper art. Usable as reference or a fallback for S11, S17, S20 and S23 if re-records fail |
| `2026-12-29 15-10-21.mp4` (51 s) | Island agent states, peek "Done", media compact | Same wallpaper; cursor size 24 |
| `2026-12-27 22-34/22-36` | Widgets, calendar, Spotlight, Overview strip | YouTube content and private tabs on screen: do not use |
| `liquid-material.mp4` | Same session as above | Same |

## 5. After the shoot

1. Revert `config/wayfire.ini` (scale, cursor size, animate duration), `liquid-glass.json` (`overrideHour`, `debug.step`, optics) and `shell.json` (schedule).
2. Restore NTP if you used approach B.
3. Note each clip's interesting timestamps (clicks, flips) in a `video/assets/footage/LOG.md`. The build uses them for `data-media-start` and click-synced SFX.
