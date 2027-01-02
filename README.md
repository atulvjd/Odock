# Odock

A native macOS menu bar app for putting your apps, files, websites, and keyboard shortcuts on any screen edge. Built with SwiftUI and AppKit; requires macOS 14 or newer.

Add **Live widget** items for a Focus Timer (start, pause, reset; right-click the buttons for 5/15/25/50-minute presets), World Clock (London, New York, Tokyo), Month Calendar, or live Memory usage, alongside the existing widgets. Each focus timer has its own session, mirrored across displays, and resets when the app quits. Edit a widget to set its focus duration, three world-clock cities and time format, calendar week start and today highlight, or memory refresh interval. Memory usage estimates active, wired, and compressed pages. These are built-in Odock widgets; third-party macOS WidgetKit widgets cannot be embedded.

Add a **Separator** item and name it for a category such as Work or Media. Drag it into position in the item list. Vertical docks show a full-width labeled line, and following items stay below that category divider. Click the label to collapse or expand everything up to the next separator. Collapsed state is saved; items remain accessible in settings for editing and reordering.

## Odock Tools

See the [1.41 feature guide](docs/1.41-tools.md) for layout protection, optional interactions, Dashboard widgets, integrations and the [widget SDK](SDK/README.md).

Open **Odock Tools** from the menu bar or app settings. Press **⌃⌥⌘Space** to search commands and dock items across profiles. Opening a widget, smart folder or system panel from the palette leaves the active profile in place.

| Section | Things to try |
| --- | --- |
| Workspace | Capture an app layout and restore it alongside a launch group. Create a temporary top dock from files or apps. Reopen recently closed apps, recent items or the last closed Brave tab. |
| Designer | Drag an item onto another to insert before it. Drop on **+** to append. Export a dock preset with items or a theme with appearance and spacing. Imported presets start disabled. Mirrored docks remain read-only. |
| Motion & icons | Try magnetic movement, a glass highlight, launch animations, floating groups, widget expansion, global icon treatments, timing curves and gestures. Per-display zoom and spacing are in Studio’s display overrides. |
| Intelligence | Enable four-hour time-of-day weighting on Frequent Apps, group Brave sites by known domains, or show shortcuts for Finder, supported browsers and VS Code. Review missing paths, duplicate destinations and last-use dates before editing. |
| System | View CPU, memory, network and thermal pressure. Check Bluetooth battery reports, open connection settings and adjust Music or Spotify volume. Use reduced polling on battery. |
| Developer | Select a trusted local repository. Check branch and working tree, inspect a listening port, start a dev server or run a saved shell command. Combine a launch group with a server command. Review GitHub requests and manage Docker containers. |
| Recovery | Save a snapshot, enable automatic snapshots, restore a previous setup or synchronize through an iCloud Drive folder. |

### Files, widgets and permissions

- Turn on **Space previews hovered files** or right-click for Quick Look. With drop routing enabled, drop documents onto an app to open them. Dropping files on a site opens the site and stages the files in Finder and Drop Shelf for manual transfer. Running a Shortcut with files requires confirmation.
- In Clipboard, use the text menu for plain text, case conversion, link extraction and whitespace cleanup. Calendar items show relative time and a Join link for recognized meeting URLs.
- Add **Activity**, **Project** or **GitHub** from the widget gallery. GitHub uses your signed-in `gh` CLI after opt-in. Docker uses the active CLI context. Commands run in the chosen directory after confirmation. Saved commands are plain text. Avoid storing credentials.
- Workspace restoration uses Accessibility and matches available windows by app and order. It cannot reconstruct unsaved documents. Accessibility also enables simulated shortcuts. Music and Spotify volume use Automation.
- The sharing option detects mirrored displays and some capture processes. Use **⌃⌥⌘H** to hide docks manually before sharing sensitive content. Bluetooth readings depend on what macOS exposes. Thermal pressure is a four-level indicator. Network rates combine traffic on en interfaces.
- Recent activity is session-only. Last-use dates and optional time-of-day counts are local. Smart grouping, temporary docks and adaptive shortcuts are display-only.

### Backup and sync

Automatic snapshots keep the latest 30 local copies and throttle writes to once per minute. Use **Save snapshot now** before major changes. A restore saves a separate recovery file. Backups cover dock profiles, including links and file paths. Clipboard, notes, developer commands and global Tools preferences stay separate.

For one-way sync, publish to a private iCloud Drive folder on one Mac and choose **Follow a trusted Mac’s file** on the other. Only follow a file whose writers you trust. Incoming changes can replace every profile. Odock checks periodically and pauses when it detects conflicting local edits. File paths must exist on each Mac. Use manual import for a one-time transfer.

Run `bash scripts/check-models.sh` and `bash scripts/check-tools.sh` to check the layout engine and Tools behavior with test fixtures.

## Match your Mac Dock

Open **Match my Mac Dock** in the Odock Studio sidebar. Preview the items before adding a separate dock to the current profile.

- **Live mirror** checks the saved macOS Dock preferences at launch, on wake and about every 15 seconds while enabled. It follows the pinned order, Finder, supported files, folders and web links, recent apps, screen edge, auto-hide, launch animation, magnification and running indicators. Use **Hide apps in Odock only** to leave an app out while keeping it pinned in macOS. Click **Apply changes** when editing an existing mirror.
- **Editable copy** takes a one-time snapshot. Edit it just like any other Odock dock. On a live mirror, **Stop syncing & keep items** converts the current saved layout into an editable dock. **Remove mirror** removes only that mirror. Both actions support Undo.
- **Position** can follow macOS or use a different edge. When both docks share an auto-hidden edge, **Leave room for Apple’s Dock** estimates the expanded space from your size and zoom settings. You can switch this off, or choose another edge to avoid triggering both docks. **All displays** puts the mirror on each connected display.
- Drag a document onto an app in a live mirror to open it with that app. On any dock, right-click an app and choose **Open files with…**. Dropping files onto regular docks still adds shortcuts.
- **Open apps** includes running apps temporarily. Turn this on for any regular dock in **Behavior**. Command-click an app to reveal it in Finder, Option-click to hide it, or right-click for window controls.
- **Layout → Fit icons in a single strip** sizes each display independently. Neighboring icons move aside on hover, with zoom reduced near tight boundaries to avoid clipping. Icons shrink down to 24 points before paging. Your saved icon size stays intact.

Odock reads local Dock preferences without changing or restarting Apple’s Dock. It saves the imported items in the current profile, including in exported backups. Web icons use the regular Odock favicon loader. Missing or unsupported entries may be skipped. If the preferences cannot be read, Odock keeps the last saved layout. The mirror uses Odock’s rendering and folder browser. Icon size (28–64 points before fitting), zoom (up to 1.5×) and timing are approximations. macOS-only features such as minimized window thumbnails, notification badges and system stack animations are not copied.

## Build and run

See the [release checklist and signing instructions](docs/release.md) for testing, notarization, installer verification and privacy settings.

```sh
bash scripts/build-app.sh
open dist/Odock.app
```

Run persistence and configuration checks with `bash scripts/check-models.sh`.

To build a drag-to-install disk image, run `bash scripts/build-dmg.sh`. The result is `dist/Odock.dmg`, containing Odock and an Applications shortcut. To package an already-built app, use `bash scripts/build-dmg.sh --skip-build`.

The settings window opens on launch. After closing it, use the stacked-squares menu bar icon to reopen settings or quit. You can copy `dist/Odock.app` to Applications.

## Make it yours

- Right-click a dock app, file, or website for quick actions. Copy a link or path, reveal a file in Finder, or move an item to another dock. Choose **Keep in Dock** on a recent app to pin it.
- Choose **Add to Favorites** from an item’s menu, then use the star in **Command Palette** to filter results across profiles. Favorites stay in their original dock positions.
- In **Navigate Dock**, type the first letters of an item’s name to jump to it across pages. Press Return to open it or Escape to exit.
- Use the diagonal arrows in **Dock preview** to inspect a long dock at a larger scale. Hover over an icon to see its name.

- Use **Check for Updates…** in the sidebar or menu bar to check the latest GitHub release. Newer versions offer a Download DMG button. Downloads go to Downloads without replacing existing files; the response size is checked against release metadata. Open the DMG, quit Odock, and replace the app in Applications manually. The updater does not install or relaunch automatically.

- Choose Personal, Work, or Study in the sidebar to switch between independent saved dock layouts. Existing docks seed all three profiles. **Control + Option + Command + P** cycles profiles; the menu bar also offers Next Profile.
- Enable **Hide in fullscreen apps** to suppress docks on the display covered by the foreground application's full-screen-sized window (including fullscreen games and video windows). This uses window geometry; it cannot identify every embedded video or game.
- Enable **Presentation mode**, or press **Control + Option + Command + H**, to hide all docks while sharing or recording your screen. Toggle it off to restore them. It is explicit rather than automatic screen-sharing detection; macOS does not provide a reliable universal signal for third-party sharing apps. Presentation mode resets on restart.

- Create multiple docks on the left, right, top, or bottom of any connected display. Docks sharing an edge are arranged next to each other. Docks use the configured column count. When an edge runs out of room, use the arrows on the dock to page through the remaining items.
- Enable **Arrange dock items** in settings (or right-click a dock and choose Arrange dock) to keep docks visible and edit them. Drop apps, files, folders, or browser URL links onto the dock or selected dock's settings. Drag an item onto another to insert it before that item; drop onto the dock background to move it to the end. Items can move between docks in the active profile; their original IDs, actions, and widget spans are preserved. During an internal drag, other docks temporarily reveal as targets. Hover over an item for an Insert before preview, or over the background for Drop at end. Canceling a drag leaves items unchanged. Drag a widget's bottom-right handle to resize it by grid cells (1–4). Turn Arrange off to return to normal click actions and edge hiding. Dropping an existing destination does not duplicate it.
- Select **Display → All displays** to mirror a dock on every connected screen. Under **Layout → Display overrides**, choose a monitor and set its icon size, position offset, or reveal delay. Each copy reveals independently. Overrides stay saved when a monitor is disconnected and return when it reconnects.
- Enable **Auto-arrange docks on this edge** to center enabled docks as a group along each display edge, with equal outer margins. Set the exact Dock gap; docks retain their configured column count. This setting applies to docks sharing that edge and temporarily overrides their manual offsets. Set Item gap separately to adjust spacing between grid items inside a dock.
- Set **Columns** and **Rows per page** independently (1–12, or Auto) to arrange a dock as a grid. Columns controls the grid width. Rows per page sets a preferred maximum. A widget can use more rows when it fits the display. Widget items have **Width** and **Height** controls (1–4 cells), including 2×1 and 1×2 shapes. Spans wider than a dock are constrained to its column count.
- Add applications, files, folders, websites, and recorded keyboard shortcuts. Edit, reorder, and remove items in settings.
- Website items fetch their favicon directly from the site, including linked icon paths. Icons are cached for the app session; unavailable icons keep the globe fallback.
- Hover over any dock item to see its name immediately, including apps, folders, websites, shortcuts, and live widgets. Folder grids show names below their icons at the configured dock scale.
- Choose **Add item → System control** for the combined system dashboard or individual Wi-Fi, Bluetooth, AirDrop, Focus, display, sound, media, mirroring, Stage Manager, appearance, keyboard, Accessibility, battery, and VPN controls. Output volume uses Core Audio when supported by the current device. Playback and brightness buttons send macOS hardware-key commands, requiring Accessibility permission; hardware/player support varies. Protected switches open their actual macOS settings panels and are labeled accordingly. This is not a complete replacement for Apple’s Control Center.
- Wi-Fi has a native-style panel with a real power switch, network scanning, connection status, and password-based joining through CoreWLAN. Nearby network discovery needs Location permission. Enterprise authentication and advanced Wi-Fi features remain available through Wi-Fi Settings. Joining or switching networks may interrupt your connection.
- Click a folder or Smart Folder to open its browser beside its dock icon. The popover uses the available space on that display, and the selected folder stays highlighted. Folder grids show names below the icons. Click subfolders to navigate, use the up arrow to return, or choose Open in Finder.
- The settings button is removed from the dock. Use the Odock menu-bar icon for settings. Existing docks move to the top edge once when upgrading to 1.2.0; you can still choose another edge afterward.
- Launch at login is enabled initially using macOS Login Items. Control it with the sidebar switch, and approve it in System Settings if macOS requests approval. Subsequent launches run in the background. Keep the app at a stable location (preferably Applications) when enabling login launch.
- Choose **Add item → Live widget** to add a live clock, calendar date tile, or system uptime tile alongside shortcuts. Widget docks expand to fit their tiles on vertical edges.
- Additional live widgets include Spotify, Battery, Storage, and System load. Spotify defaults to 3×2 cells with album art, track/artist, playback progress, and previous/play/next buttons. Click Connect Spotify and allow Automation access; it works with the installed Spotify Mac app, not its browser player. Battery and other status widgets default to 2×2 with compact layouts available. Battery reports charging/power state; Storage shows available space; System load shows the one-minute load average, not CPU utilization.
- **Quick Notes** and **Clipboard History** are available under Add item → Live widget. Notes save automatically to `~/Library/Application Support/Odock/notes.json` and support search, copying, and deletion. Clipboard history starts off. Enable Capture for new text copies and optionally include PNGs. It keeps up to 50 entries in memory, supports search/removal/clear, and forgets them on quit. Click a clip to copy it, then paste with Command-V. Confidential/transient pasteboard markers are skipped, but unmarked sensitive text can still be captured; pause Capture when needed. History is not uploaded or saved to disk.
- Adjust icon size and position. Hidden docks reveal only at the outermost point of the actual screen edge beside their dock segment. Moving near the edge, hovering over the dock’s resting area, or dragging a scrollbar does not reveal them. After revealing, move onto the dock to use its items, then move away to hide it. This works across the space reserved by the macOS menu bar and system Dock.
- Under **Reveal & Animation**, choose Slide, Slide & fade, or Instant. Set reveal delay (0–1.5 seconds), animation duration (0.1–1.2 seconds), and hide delay (0–1 second) separately for each dock. Existing docks start with a 0.2-second reveal delay, a 0.3-second slide, and a 0.15-second hide delay. System Reduce Motion disables sliding.
- Assign **Option + Command + 1–9** to pause or resume a dock's hover activation. A hotkey never pins a dock open. Choose distinct hotkeys for each dock.
- Enable or disable individual docks. Layout, Appearance, and Behavior edits stay in the preview until you choose **Apply to dock**. Item edits save immediately. The setup is stored in `~/Library/Application Support/Odock/configuration.json`.
- Running application items show an accent-colored dot. Click to activate an open app; right-click for Show windows, Bring to front, Hide/Show, and normal Quit. Window listing and raising require Accessibility access and depend on the app exposing its windows.
- Under **Appearance**, set **Hover magnification** from 1× to 1.5× and choose how many neighboring icons grow. Under **Layout**, use **Group spacing** to adjust your plain dividers. Edit a divider in **Items** to customize its spacing or line thickness. The preview responds to hover, opens sample folder contents, and plays the configured timing when you choose **Try reveal**.
- Press **Control + Option + Command + D** or select **Navigate Dock** from the menu bar. Use arrows or Tab to move, Return to activate, and Escape to close. Page Up and Page Down move between dock pages.

Keyboard shortcut items send their recorded keys to the focused application. On first use, macOS requests **System Settings → Privacy & Security → Accessibility → Odock**. Application, file, and website actions do not need that permission. Position, display, and keyboard mappings depend on your Mac; shortcut labels use the keyboard layout active when recorded.

The app is locally ad-hoc signed for development. Distribution signing, drag-and-drop, and custom themes are not included yet.

## Search and backups

Use **Control + Option + Command + Space** or **Command Palette** in the menu bar to search item names, destinations, profiles, and dock names. Return opens the selected result. Widgets, smart folders and system controls open in a separate window. Results include collapsed and disabled docks across profiles.

Use **Export backup** and **Import backup** in the settings sidebar to transfer all profiles, dock layouts, appearance, and widget preferences as JSON. Import replaces the setup after confirmation and saves a recovery JSON beside the configuration in Application Support/Odock. Notes, clipboard history, login registration, and running timer sessions are excluded. File destinations still need to exist on the receiving Mac.

## Gallery and utilities

Open **Widget gallery** from a dock's Items tab to preview widgets and select width/height before adding. Gallery previews are read-only. **Dock presets** in the sidebar creates a new Coding, Study, Media, or Everyday dock without replacing existing docks.

Upcoming Events shows the next seven days; Reminders shows incomplete tasks and supports completion. Choose **Connect / Refresh** to grant Calendar or Reminders access. These widgets refresh every minute while visible. Calendar events are read-only.

The **Drop Shelf** temporarily holds file references for the current app session. Drop files on the tile, drag individual names or **Drag all files** into another app, remove references, or clear the shelf. Original files are never deleted or moved by clearing it.

Sidebar **Undo / Redo** (Command-Z / Shift-Command-Z in settings) keeps the last 50 dock layout changes, including item removal and appearance edits. History resets when switching profiles or importing a backup and does not cover reminder completion, notes, or file operations.

Edit an app, website, file, or keyboard shortcut and expand **Custom icon** to choose a symbol, color, or image. Images are embedded in the setup, including backups. Widgets and category dividers retain their functional layouts.

The v1.27 dock attempted to scale the entire view into its panel after calculating a clipped panel size. This changed the rendered geometry and interaction area together, and duplicate running app instances complicated diagnosis. In v1.28, the replacement layout divided each edge equally among docks and silently increased a vertical dock’s display columns to fit its share. With two enabled docks on the same edge, a dock saved as one column could therefore appear as two. The saved setting was correct, but the rendered copy was changed. The layout now uses the configured columns and natural content size without that per-dock override. The dock now divides overflow into pages while keeping the configured columns. When several docks share an edge, smaller docks receive their needed space first and larger docks share the rest.


Under **Appearance**, choose **Apply a finish** for Graphite, Frost, Paper, or Studio. Each finish changes only appearance options and can be customized or undone.

Open **Command Palette** with Control–Option–Command–Space. Search matches item names, types, dock names, profiles, and destinations. Use the arrow keys and Return to open a result. Launching a shortcut in another profile leaves the active profile in place.

### Workspace and window controls

- In app settings, enable **Preview windows on hover** to see up to six on-screen windows after 600 ms. Screen Recording allows image previews. Accessibility allows window selection and tiling. Right-click a running app or a window row to arrange windows. Some apps enforce minimum sizes.
- Add a **Project workspace** to open apps, files, folders and links together. The VS Code option also opens the selected folder in the editor. Capturing open apps saves their paths, not window contents or unsaved documents.
- Use **Only in app** in the item editor for contextual tools. In app settings, assign an app to a profile to switch after activation. Unassigned apps leave the current profile in place.
- Single-strip magnification follows the pointer. Optional wallpaper tint samples the primary display's local wallpaper image every minute when its URL changes. Unavailable images fall back to the configured style.
- Open **Notes → Clipboard** to opt into capture, search, pin or reuse clips. PNG capture is separately opt-in. History holds up to 50 entries in memory, including up to 10 PNGs of 2 MB each. Clearing history or quitting removes pins too. Unmarked sensitive copies can be captured.
