# MacLuma

A native, battery-optimized live video wallpaper application for macOS (Apple Silicon & Intel, macOS 14+).

## Features

- **Hardware-Accelerated Video Wallpapers:** Uses `AVQueuePlayer`, `AVPlayerLooper`, and `AVPlayerLayer` with VideoToolbox hardware decoding (HEVC / H.264) for seamless gapless looping and minimal CPU/GPU usage.
- **Desktop Layer Rendering:** Places borderless, click-through `NSWindow` layers directly behind desktop icons across all Mission Control Spaces (`canJoinAllSpaces`, `stationary`, `ignoresCycle`) without blocking display sleep.
- **Smart Battery & Power Optimization:**
  - **Per-Display Occlusion Detection:** Uses an exact sweep-line rectangle union over visible windows (`CGWindowListCopyWindowInfo`) to pause playback automatically on any display covered by fullscreen, maximized, or split-screen apps.
  - **Battery & Low Power Mode Aware:** Reactively monitors power source and battery level via `IOKit.ps` (zero polling) and `ProcessInfo.isLowPowerModeEnabled` — pause on battery, below a custom battery %, or in Low Power Mode.
  - **Thermal Protection:** Automatically pauses during `.serious` or `.critical` macOS thermal states.
  - **Sleep & Lock Aware:** Immediately pauses when the screen locks or display sleeps, and suspends occlusion checks while asleep.
  - **Audio Track Disabling:** Disables audio tracks when muted so CoreAudio isn't kept awake unnecessarily.
- **Multi-Monitor Support:** Assign the same wallpaper across all screens or pick a unique video per display, with live hot-plug detection.
- **Native Menu Bar & Library UI:**
  - Menu bar popover with live status, power telemetry, quick Play/Pause, wallpaper switcher, and quick battery toggles.
  - Drag-and-drop video library with automatic thumbnail generation, scaling modes (`Fill`, `Fit`, `Stretch`), playback speed control, and Launch at Login (`SMAppService`).

## Requirements

- macOS 14.0 (Sonoma) or later
- Swift 6.0+ / Xcode Command Line Tools

## Build & Run `.app` Bundle

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
open dist/MacLuma.app
```

To install into `/Applications`:

```bash
cp -R dist/MacLuma.app /Applications/
```

## Build DMG Installer

```bash
./scripts/build_dmg.sh
```

This builds `dist/MacLuma.app` (pass `--skip-build` to reuse an existing build), packages it alongside an `/Applications` symlink into `dist/MacLuma-<version>.dmg`, and prints the DMG path and SHA-256 checksum.

## Run Unit Tests

```bash
swift test
```

*(If running with standalone Command Line Tools without Xcode.app, use:)*

```bash
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

## Architecture

```
Sources/
├── MacLumaCore/
│   ├── Models/          # WallpaperItem, PowerOptimizationSettings, SystemModels
│   ├── Storage/         # WallpaperStore (JSON persistence & AVAssetImageGenerator thumbnails)
│   ├── Engine/          # DesktopWallpaperWindow, VideoWallpaperView, DisplayManager
│   └── Optimization/    # PowerMonitor (IOKit), OcclusionMonitor, OcclusionCalculator,
│                        # PlaybackPolicy, LaunchAtLoginManager, MacLumaController
└── MacLuma/
    ├── MacLumaApp.swift # MenuBarExtra + Settings Window + AppDelegate
    └── Views/           # MenuBarPopoverView, MainDashboardView, WallpaperLibraryView,
                         # DisplaysView, BatteryOptimizationView, GeneralSettingsView
```

## Tips for Best Battery Life

1. Prefer **HEVC (H.265)** or **H.264** `.mp4`/`.mov` videos so macOS decodes them on Apple Silicon's dedicated media engine.
2. Keep **Mute Audio** enabled to prevent unnecessary CoreAudio wakeups.
3. Keep **Pause When Desktop Covered** enabled (default: 90% coverage) so playback uses 0% energy while you work in apps.
