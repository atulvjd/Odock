# Odock

A native macOS menu bar app for putting your apps, files, websites, and keyboard shortcuts on any screen edge. Built with SwiftUI and AppKit; requires macOS 14 or newer.

## Build and run

```sh
bash scripts/build-app.sh
open dist/Odock.app
```

Run persistence and configuration checks with `bash scripts/check-models.sh`.

To build a drag-to-install disk image, run `bash scripts/build-dmg.sh`. The result is `dist/Odock.dmg`, containing Odock and an Applications shortcut. To package an already-built app, use `bash scripts/build-dmg.sh --skip-build`.

The settings window opens on launch. After closing it, use the stacked-squares menu bar icon to reopen settings or quit. You can copy `dist/Odock.app` to Applications.

## Make it yours

- Create multiple docks on the left, right, top, or bottom of any connected display. Docks sharing an edge are arranged next to each other; long docks scroll.
- Add applications, files, folders, websites, and recorded keyboard shortcuts. Edit, reorder, and remove items in settings.
- Adjust icon size and position. Enable auto-hide to reveal a dock when the pointer reaches its area along the screen edge, inside the macOS menu bar and system Dock boundaries.
- Assign **Option + Command + 1–9** to toggle a dock. An auto-hiding dock stays open after its hotkey is pressed until the next press. Choose distinct hotkeys for each dock.
- Enable or disable individual docks. Settings save automatically to `~/Library/Application Support/Odock/configuration.json`.

Keyboard shortcut items send their recorded keys to the focused application. On first use, macOS requests **System Settings → Privacy & Security → Accessibility → Odock**. Application, file, and website actions do not need that permission. Position, display, and keyboard mappings depend on your Mac; shortcut labels use the keyboard layout active when recorded.

The app is locally ad-hoc signed for development. Distribution signing, automatic login launch, drag-and-drop, and custom themes are not included yet.
