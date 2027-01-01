//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "./services"
import "./modules"

ShellRoot {
    id: root

    // Per-monitor shell chrome, desktop widgets & unified Liquid Glass overlay host
    Variants {
        model: Quickshell.screens

        Scope {
            required property ShellScreen modelData

            WallpaperLayer {
                targetScreen: modelData
            }

            TopBar {
                targetScreen: modelData
            }

            Dock {
                targetScreen: modelData
            }

            DesktopWidgets {
                targetScreen: modelData
            }

            OverlayHost {
                targetScreen: modelData
            }
        }
    }

    // Native Wayland ext-session-lock-v1 Material Glass Lock Screen (auto-spawns per monitor)
    LockScreen {}

    // IPC endpoints triggered by Wayfire keybinds (qs -c material-glass ipc call shell <method>)
    IpcHandler {
        target: "shell"

        function toggleSpotlight(): void {
            ShellState.togglePopover("spotlight");
        }

        function toggleClipboard(): void {
            ShellState.togglePopover("clipboard");
        }

        function toggleControlCenter(): void {
            ShellState.togglePopover("control");
        }

        function toggleCalendar(): void {
            ShellState.togglePopover("calendar");
        }

        function toggleIsland(): void {
            ShellState.togglePopover("island");
        }

        function toggleNotifications(): void {
            ShellState.togglePopover("notifications");
        }

        function toggleSystemMenu(): void {
            ShellState.togglePopover("system");
        }

        function toggleWeather(): void {
            ShellState.togglePopover("weather");
        }

        function toggleSettings(): void {
            ShellState.togglePopover("settings");
        }

        function toggleDisplays(): void {
            ShellState.togglePopover("displays");
        }

        function toggleWidgets(): void {
            ShellState.widgetsVisible = !ShellState.widgetsVisible;
        }

        function showVolumeOsd(): void {
            ShellState.showOsd(SystemService.volumeIcon(), "Volume", SystemService.volume, SystemService.muted);
        }

        function showMicOsd(): void {
            SystemService.refreshMicForOsd();
        }

        function toggleMicMute(): void {
            SystemService.toggleMicMute();
            micOsdDelay.restart();
        }

        function showBrightnessOsd(): void {
            SystemService.refreshBrightness();
            brightOsdDelay.restart();
        }

        function showKbdBrightnessOsd(): void {
            SystemService.refreshKbdBrightness(true);
        }

        function setWallpaper(path: string): void {
            ShellState.setWallpaper(path);
        }

        function setWallpaperForMode(mode: string, path: string): void {
            ShellState.setWallpaper(path, mode);
        }

        function toggleThemeMode(): void {
            Theme.toggleMode();
        }

        function setThemeMode(mode: string): void {
            Theme.setMode(mode);
        }

        function openScreenSharePicker(payloadJson: string): void {
            ShellState.openScreenSharePicker(payloadJson);
        }

        function closeScreenSharePicker(requestId: string): void {
            ShellState.cancelScreenShare(requestId);
        }

        function lock(): void {
            LockState.lock(false);
        }
    }

    Connections {
        target: SystemService

        function onKbdBacklightEvent(level, maxLevel) {
            const frac = maxLevel > 0 ? Math.max(0, Math.min(1, level / maxLevel)) : 0;
            const labelText = level <= 0 ? "Off" : (Math.round(frac * 100) + "%");
            ShellState.showOsd(SystemService.kbdBrightnessIcon(), "Keyboard", frac, level <= 0, labelText, true);
        }

        function onMicOsdReady(muted, volume) {
            ShellState.showOsd(
                muted ? "mic_off" : "mic",
                "Microphone",
                muted ? 0 : volume,
                muted,
                muted ? "Microphone Off" : "Microphone On",
                false
            );
        }
    }

    Timer {
        id: brightOsdDelay
        interval: 80
        onTriggered: {
            const ic = SystemService.brightness > 0.6 ? "brightness_high" : (SystemService.brightness > 0.3 ? "brightness_medium" : "brightness_low");
            ShellState.showOsd(ic, "Brightness", SystemService.brightness, false);
        }
    }

    Timer {
        id: micOsdDelay
        interval: 50
        onTriggered: SystemService.refreshMicForOsd()
    }

    // Automatic idle lock via Wayland ext-idle-notify-v1 -> Material Glass LockScreen
    IdleMonitor {
        id: idleLockMonitor
        enabled: ShellConfig.idleAutoLockEnabled && ShellConfig.idleLockTimeout > 0
        timeout: ShellConfig.idleLockTimeout
        respectInhibitors: ShellConfig.idleRespectInhibitors
        onIsIdleChanged: {
            if (isIdle) {
                LockState.lock(true);
            }
        }
    }
}
