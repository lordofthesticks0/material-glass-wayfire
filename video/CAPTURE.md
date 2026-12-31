# CAPTURE: shot-by-shot recording guide for "One Day in Glass"

Every pixel of the shell in this film is a real screen recording. Footage ids match [`SPEC.md`](SPEC.md). Decisions locked in: **resolved 120 BPM HyperFrames catalog music (`bgm_001.wav` + `bgm_002.wav`)**, **zero voiceover**, **`timedatectl` per-take clock control**, **casual wallpapers & everyday setup**, and **unconstrained runtime (3:12)**.

---

## 1. Pre-shoot setup (once)

| Setting | Value | Notes |
|---|---|---|
| Recorder | **OBS Studio** (`/usr/bin/obs`, installed) — PipeWire Screen Capture, 60 fps, CQP 12–14 / near-lossless x264. (Optional CLI alternative if installed: `wf-recorder -r 60 -c libx264 -p crf=12 -p preset=veryfast`) | 60 fps, near-lossless so punch-ins stay sharp |
| Resolution | `1920×1080` at `60 Hz` (`eDP-1` native) | Matches render output 1:1 |
| Normal passes | Display Scale `1.25x` (default) | Used for **W** and **P** framings |
| **Macro passes** | Display Scale `2.0x` (switchable live in **Settings → Wayfire → Display Scale** or `config/wayfire.ini`) | UI renders natively 1.6× larger so **C** close-ups are razor-sharp |
| Cursor | `Cursor Size = 64` (switchable live in **Settings → Wayfire → Input & Touchpad** or `config/wayfire.ini`, currently `24`) | ~6% of frame height so clicks read clearly on phones |
| Wallpapers | Keep your casual wallpapers (`unika.png` dark, `nago.png` light; plus `cloudberry.png` / `strivemay.png` / `dizzynoth.png` in `~/Pictures/Wallpapers/` for the Settings swap) | Casual personal showcase |
| Identity & apps | Your normal user & everyday apps (`Files`, `kitty`, `Helium`, `Aeri`, `Antigravity`). Just close anything you personally don't want on screen (DMs, passwords, banking) | Casual, zero fuss |
| Music during capture | Record **silent** (no desktop audio track; zero voiceover). Queue the two resolved HyperFrames catalog tracks in `Aeri`: **Track 1 = `video/.media/audio/bgm/bgm_001.wav`** (58 s, 120 BPM) and **Track 2 = `video/.media/audio/bgm/bgm_002.wav`** (10 s, 120 BPM, looped or padded to ~20 s for capture) | Every filmed CAVA ring/bar dances in lockstep with the final soundtrack |
| Two contrasting album covers (for S23) | Wrap `bgm_001.wav` and `bgm_002.wav` into two MP3s with **two strongly contrasting embedded covers** (one warm, one cool) so `wf-theme` triggers two vivid full-desktop recolours in `play-recolor`: see snippet below | Ready to run immediately with `ffmpeg` |

> [!CAUTION]
> `config/wayfire.ini` is tracked in git and symlinked to `~/.config/wayfire.ini`. Changing Display Scale, Cursor Size, or `[animate]` duration (even via the Settings GUI) edits the tracked file in place. Revert it after the shoot (see §5).

### Preparing the two `Aeri` capture tracks (with contrasting covers)

```bash
# Pick any two contrasting square/wallpaper images as covers (e.g. warm orange/red vs cool cyan/blue)
ffmpeg -y -i video/.media/audio/bgm/bgm_001.wav -i <warm-cover.jpg> \
  -map 0:a -map 1:v -c:a libmp3lame -b:a 320k -id3v2_version 3 \
  -metadata title="Glass at Dusk" -metadata artist="Material Glass" \
  /tmp/mg-track1-warm.mp3

# Loop bgm_002's exact 8 s (4-bar) musical phrase seamlessly 3x (24 s total) for capture
ffmpeg -y -i video/.media/audio/bgm/bgm_002.wav -i <cool-cover.jpg> \
  -filter_complex "[0:a]atrim=0:8,asetpts=PTS-STARTPTS,aloop=loop=2:size=352800[a]" \
  -map "[a]" -map 1:v -c:a libmp3lame -b:a 320k -id3v2_version 3 \
  -metadata title="Refraction" -metadata artist="Material Glass" \
  /tmp/mg-track2-cool.mp3
```

### Optional desktop automation (`computer-use-linux` MCP)

`computer-use-linux` is verified ready on this Wayfire session (`uinput` absolute pointer, `wtype` keyboard input, `wlr-foreign-toplevel` window listing/focus, `grim`, and AT-SPI — zero blockers). Once you decide to start recording:

- **Automatable takes (~24 of 29 clips):** cursor sweeps (`pointer-gel-macro`, `titlebar-macro`), clicking top-bar pills / widgets / Control Center / Dock context menu / all 4 Settings tabs, Spotlight & Window Spread typing, shortcut chords (`Super+W/R/D/S/V/H/←/→/↑/↓`, `Alt+Tab`), scripted `config/liquid-glass.json` sweeps (`lock-macro-dawn`, `glass-steps-macro`, `lock-macro-night`), and triggering notifications (`notify-send`).
- **Manual / assisted steps:** `sudo timedatectl` clock jumps (unless granted temporary NOPASSWD), PAM password entry in `lock-dawn`, and starting/stopping OBS (or installing `wf-recorder` so the agent can start/stop recordings directly per take).

---

## 2. Clock workflow (`timedatectl`, locked)

Disable NTP once before starting, and move the clock **strictly forward** across today's date (`06:12` → `23:40`) so browser TLS certificates and app logs stay happy:

```bash
# Start of shoot
sudo timedatectl set-ntp false

# Helper: keep today's date, jump to any HH:MM:SS
setclock() { sudo timedatectl set-time "$(date +%F) $1"; }
```

- Keep `theme.autoSchedule.enabled = true` (`lightStart: "07:00"`, `darkStart: "17:00"`) and `lighting.timeOfDay.overrideHour = -1` (except for the two explicit lock-screen bevel macros `lock-macro-dawn` and `lock-macro-night`).
- For the two scheduled flips (`flip-0700` and `flip-1700`), set the clock to `06:59:50` / `16:59:50`, hit record immediately, and wait ~10 s for the live scheduled transition.

---

## 3. Recording order & shot list

Record into `video/assets/footage/<id>.mp4` with ~2 s of handle before and after each action. Ordered chronologically (`06:12` → `23:40`) and grouped by Display Scale to minimize switching.

### Act 1 · Dawn (`06:12` → `07:00`)

| id | Shot | Clock (`setclock`) | Scale | Mode | What to record | Length |
|---|---|---|---|---|---|---|
| `lock-macro-dawn` | S01 | `06:12:00` | **2.0x** | dark | Park cursor off-screen. Sweep `lighting.timeOfDay.overrideHour` from `5.6` → `6.4` over ~6 s (scripted writes to `config/liquid-glass.json`, which hot-reloads in 60 ms) while locked (`Super+L`) with music playing & an agent active so the **unified `hubCard` top-left bevel** warms from moon blue to dawn amber | 10 s |
| `lock-dawn` | S01–S02 | `06:12:00` | 1.25x | dark | Reset `overrideHour = -1`. Lock (`Super+L`) with music playing (Circular CAVA ring active) & an Antigravity agent visible. Hold 3 s, type password cleanly, press Enter, let desktop spring in & settle | 15 s |
| `flip-0700` | S03 | `06:59:50` | 1.25x | dark → light | Clean desktop, no windows, Desktop Widgets visible, idle (no music). Start recording immediately and let `07:00:00` trigger the live wallpaper crossfade & light-glass switch | 20 s |
| `pointer-gel-macro` | S04 | `07:05:00` | **2.0x** | light | 1) Slow cursor sweep along top-left pill & Dock (`Auto-Hide` temporarily off) showing **pointer light follow**. 2) Click-hold and gently drag a Desktop Widget card to show **Press Internal Glow + Elastic Gel Pull**, then release. 3) Drag a window behind the Dock so live `mg-glass` refracts it | 18 s |

### Act 2 · Morning (`08:30`)

| id | Shot | Clock (`setclock`) | Scale | Mode | What to record | Length |
|---|---|---|---|---|---|---|
| `widgets` | S05 | `08:30:00` | 1.25x | light | Clean desktop, no media playing. Press `Super+W` (hide), pause 1 s, press `Super+W` (show) so all 4 telemetry/quota rings animate in | 8 s |
| `weather-cal-idle` | S06 | `08:31:00` | 1.25x | light | 1) Click top-bar weather pill, pause 2 s, click outside. 2) Right-click Dynamic Island → Calendar opens, click `›` twice, click month title to jump back to today, close. 3) Left-click idle Dynamic Island → minimal greeting + big seconds clock expands, hold 2 s, collapse | 18 s |
| `spotlight` | S07 | `08:32:00` | 1.25x | light | `Super+R`, pause 0.5 s (quick chips visible), type `=12*(4+3)` (hold on `84`), select all, type `files`, hover the inline Pin (`keep`) icon, press Enter | 15 s |
| `windows-open` | S08 | `08:33:00` | 1.25x | light | Launch Files, kitty (`fastfetch`), and Helium (repo GitHub page) ~0.5 s apart from Dock so `mg_open` springs show clearly | 10 s |
| `titlebar-macro` | S08 | `08:33:30` | **2.0x** | light | Close-up pass on a server-side decorated window titlebar (`libmaterial-glass-decor.so`): sweep cursor across minimize, maximize, and close buttons to show animated hover states | 8 s |
| `snap-vswitch` | S09 | `08:34:00` | 1.25x | light | Focus kitty or Files. `Super+←`, quickly `Super+→` (mid-flight retarget!), `Super+KP7` (quarter snap), `Super+↑` (maximize), `Super+↓` (restore), then `Super+Alt+→` and `Super+Alt+←` (`vswitch`) | 12 s |
| `minimize-dock` | S10 | `08:35:00` | 1.25x | light | Ensure `Auto-Hide Dock` is on. `Super+H` on Files (funnels into Dock). Move cursor to bottom edge so Dock springs up, sweep smoothly across all icons (magnification wave), right-click an icon → toggle Auto-Hide, toggle Liquid Glass off (hold 1.5 s) and back on | 18 s |

### Act 3 · Midday (`11:10`)

| id | Shot | Clock (`setclock`) | Scale | Mode | What to record | Length |
|---|---|---|---|---|---|---|
| `alttab` | S11 | `11:10:00` | 1.25x | light | 4–5 windows open. Hold `Alt`, press `Tab` 5 times rapidly (rapid-Tab elevation wave), release to commit | 8 s |
| `menu-overview-spread` | S12 | `11:11:00` | 1.25x | light | 1) Click `FedoraLogo` → System Menu opens, click `"Overview"`. 2) Drag a window card onto `+` in top workspace strip to create a new space; click `×` on a spare window card (bouncy reflow); click empty background to exit. 3) Press `Super+S` (Window Spread), type `kit` (`scale-title-filter`), press Enter | 24 s |
| `showdesk` | S13 | `11:12:00` | 1.25x | light | 3–4 windows open. `Super+D` (staggered sweep clears widgets), wait 1.5 s, `Super+D` (windows spring back), then `Super+W` twice | 10 s |
| `shot-clip` | S14 | `11:13:00` | 1.25x | light | `Super+Shift+S`, drag `slurp` box over Helium. Press `Super+V` (Clipboard opens with new PNG thumbnail at top), type `screen`, hover delete icon, press Enter | 15 s |
| `screenshare` | S15 | `11:14:00` | 1.25x | light | In Helium, open a `getDisplayMedia` test page (e.g. `webrtc.github.io/samples` → Screen Capture), click Start → **ScreenSharePicker** opens; click display card, click `"Share"` | 12 s |
| `osd-macro` | S16 | `11:15:00` | **2.0x** | light | Tap Volume Up ×3, pause 1 s, Brightness Down ×2, pause 1 s, Keyboard Backlight Up, pause 1 s, `Fn+F4` Mic Mute toggle (red `Microphone Off`) | 12 s |

### Act 4 · Afternoon (`15:20`)

| id | Shot | Clock (`setclock`) | Scale | Mode | What to record | Length |
|---|---|---|---|---|---|---|
| `island-agents-macro` | S17–S18 | `15:20:00` | **2.0x** | light | Trigger a short Antigravity task with a 3–4 step checklist: catch compact breathing dot/progress ring + a step peek (`2/4`), click island to morph into **Mission Control** (toggle Agents/Media switcher pill if media paused or idle), collapse, then catch `"Done · <title>"` peek | 45–60 s (trim) |
| `toasts` | S18 | `15:22:00` | 1.25x | light | Send two clean desktop notifications (`notify-send` or real app notifications) ~1 s apart so they stack top-right; click one to dismiss | 10 s |
| `notif-dnd` | S19 | `15:23:00` | 1.25x | light | Click desktop bell → **NotificationsPopover** opens showing history; toggle **DND** pill on, close popover so bell shows `notifications_off` + purple dot (and optionally toggle DND back off afterwards) | 12 s |
| `control` | S20 | `15:24:00` | 1.25x | light | Tap `Super` → **ControlCenter**. Hover Account Card ~1 s (dwell hairline → red `"Log Out"`), move away. Toggle Wi-Fi off/on, Bluetooth, Focus, cycle Power Profile ×3, tap Wobbly chip, drag Sound slider, click Output Device Selector pill to expand PipeWire sinks, drag amber Display slider | 28 s |

### Act 5 · Evening (`17:00`) — Payoff

| id | Shot | Clock (`setclock`) | Scale | Mode | What to record | Length |
|---|---|---|---|---|---|---|
| `flip-1700` | S21 | `16:59:50` | 1.25x | light → dark | Keep Files (Nautilus) open on the left so GTK dark sync is visible alongside Desktop Widgets. Start recording immediately and let `17:00:00` trigger the live dark-mode flip | 22 s |
| `play-recolor` | S22–S23 | `17:01:00` | 1.25x | dark | `Aeri` open in background, loaded with Track 1 (warm cover) & Track 2 (cool cover) using the catalog audio, **paused**, `dynamicFromAudio: true`, Files visible. Wait 2 s, press `KEY_PLAYPAUSE` → let Now Playing widget appear & Track 1 recolour settle (~4 s) → click Dynamic Island (Expanded Media 48-bar CAVA, hold ~4 s) → click Next Track → let Track 2 recolour sweep (~4 s) → collapse island, hold 3 s | 35 s |

### Act 6 · Night (`20:00` → `23:40`) — Settings & Lock

| id | Shot | Clock (`setclock`) | Scale | Mode | What to record | Length |
|---|---|---|---|---|---|---|
| `settings-shell` | S24–S25 | `20:00:00` | 1.25x | dark | Click desktop gear → **SettingsPopover** (`Shell & Theme`). 1) Toggle `Liquid Glass Shader` off (hold 1.5 s) → on. 2) Toggle `Wobbly Windows` on → drag Files briefly in jelly wobble, then switch back to Settings (and turn Wobbly off if preferred). 3) In `Wallpaper`, pick `Dark Mode` target, click another wallpaper (`cloudberry.png` or `strivemay.png`) for 650 ms crossfade, then back to `unika.png`. 4) In `Material 3 Dynamic Theme`, click 4 Scheme Variants (`Vibrant` → `Expressive` → `Fruit Salad` → `Monochrome` → `Content`), pausing ~1.5 s on each. 5) Toggle `Show Seconds` / `12-Hour Clock`. 6) Smoothly scroll down past `Dynamic Island`, `Music & Media`, and `Dynamic Workspaces` | 65 s |
| `settings-glass` | S26 | `20:02:00` | 1.25x | dark | **Liquid Glass** tab: show `Dark Glass` / `Light Glass` selector; click `Surface Style` through `Liquid` → `Frosted` → `Clear` → `Hybrid` → `Liquid` (~1.5 s each); push `Spectral Dispersion` & `Refraction Pull` up (then click override reset); toggle `Lock Manual Hour (Preview)` and smoothly scrub `Preview Hour` `0 → 24` (then unlock); scroll past `Bouncy Motion & Press Glow` | 40 s |
| `glass-steps-macro` | S26 | `20:03:00` | **2.0x** | dark | Frame one large `GlassCard` (e.g. Control Center or Settings card). Step `debug.step` through `0`, `1`, `2`, `3`, `4`, `5`, `9`, holding ~1.5 s each (easiest via a small bash loop writing `config/liquid-glass.json` so the cursor stays out of frame) | 16 s |
| `settings-wf-lock` | S27–S28 | `20:04:00` | 1.25x | dark | **Wayfire** tab: scroll past `[decoration]` & `[blur]`, raise `Animation Duration` in `[animate]`, open kitty (`Super+T`) to show slow-mo spring, close kitty, **restore duration**, scroll `[mg-switcher]`, `Display, Overview & Idle`, and `[input]`. Switch to **Lock Screen** tab: pause 3 s on `Material Glass Lock Screen & Idle Auto-Lock` + `"Test Material Glass Lock Screen"`, then scroll through Hyprlock Fallback sections; close Settings | 38 s |
| `power-lock` | S29 | `23:40:00` | 1.25x | dark | Music playing in `Aeri`, an Antigravity agent active/completing. Tap `Super` → click **Shutdown** → let `PowerCountdownOverlay` drain `5… 4… 3…` → click **Cancel** at `2`. Pause 0.5 s, press `Super+L` so native `LockScreen.qml` fades in under moonlight (`23:40`) | 18 s |
| `lock-macro-night` | S30 | `23:40:00` | **2.0x** | dark | Set `overrideHour = 23.6`, lock (`Super+L`), park cursor off-screen, match exact framing of `lock-macro-dawn` on `hubCard` top-left bevel, hold 6 s | 8 s |
| `endcard-wall` | S31 | — | still | dark | Copy `~/Pictures/Wallpapers/unika.png` into `video/assets/` (paired with dark profile values from `config/liquid-glass.json`) | — |

---

## 4. Existing recordings in `~/Videos` (optional casual fallbacks)

Since this is a casual showcase, existing clips can be reused if you want to skip re-recording a beat (note that they were captured at cursor size `24` and without the final catalog track):

| File | Usable for | Caveat |
|---|---|---|
| `2026-12-29 15-44-45.mp4` (36 s) | S11 (Alt+Tab), S17 (island peek `2/4`), S20 (Control Center), S23 (expanded Media) | Cursor size 24; different song on CAVA |
| `2026-12-29 15-10-21.mp4` (51 s) | S17–S18 (Antigravity island states & `"Done"` peek) | Cursor size 24 |
| `2026-12-27 22-34/22-36` & `liquid-material.mp4` | Reference only | Busy YouTube homepage / extra browser tabs distract from the shell |

---

## 5. Post-shoot cleanup checklist

1. Restore real time:
   ```bash
   sudo timedatectl set-ntp true
   ```
2. Revert temporary shoot tweaks in tracked/config files:
   ```bash
   cd /home/lordofthesticks/Projects/material-glass
   git diff config/wayfire.ini
   git checkout -- config/wayfire.ini
   ```
   Also restore `overrideHour = -1`, `debug.step = 9`, `cursor_size = 24`, `scale = 1.25`, and any temporary slider edits in `config/liquid-glass.json` / `config/shell.json`.
3. Optionally drop rough timestamps of clicks/flips into `video/assets/footage/LOG.md` (or hand the clips over and we'll probe them with `npx hyperframes measure`).
