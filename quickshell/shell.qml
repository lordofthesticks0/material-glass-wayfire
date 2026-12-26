//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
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

        function toggleWidgets(): void {
            ShellState.widgetsVisible = !ShellState.widgetsVisible;
        }

        function showVolumeOsd(): void {
            ShellState.showOsd(SystemService.volumeIcon(), "Volume", SystemService.volume, SystemService.muted);
        }

        function showBrightnessOsd(): void {
            SystemService.refreshBrightness();
            brightOsdDelay.restart();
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
    }

    Timer {
        id: brightOsdDelay
        interval: 80
        onTriggered: {
            const ic = SystemService.brightness > 0.6 ? "brightness_high" : (SystemService.brightness > 0.3 ? "brightness_medium" : "brightness_low");
            ShellState.showOsd(ic, "Brightness", SystemService.brightness, false);
        }
    }
}
