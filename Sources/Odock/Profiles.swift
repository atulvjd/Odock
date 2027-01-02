import AppKit
import SwiftUI

struct DockProfile: Identifiable, Codable {
    var id = UUID()
    var name: String
    var docks: [DockConfiguration]
}

struct ProfileConfiguration: Codable {
    var profiles: [DockProfile]
    var activeID: UUID
    var hideFullscreen = false
}

extension DockStore {
    func loadProfiles() {
        let url = location.deletingLastPathComponent().appendingPathComponent("profiles.json")
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                let saved = try JSONDecoder().decode(ProfileConfiguration.self, from: Data(contentsOf: url))
                try LayoutValidation.check(saved)
                profiles = saved.profiles
                activeProfileID = saved.activeID
                hideFullscreen = saved.hideFullscreen
                if let profile = profiles.first(where: { $0.id == activeProfileID }) { docks = profile.docks }
            } catch { self.error = "Could not load profiles: \(error.localizedDescription)" }
        } else {
            profiles = [DockProfile(name: "Personal", docks: docks), DockProfile(name: "Work", docks: docks), DockProfile(name: "Study", docks: docks)]
            activeProfileID = profiles.first?.id
        }
        profilesReady = true
    }
    func saveProfiles() {
        guard !safeMode,profilesReady, let id = activeProfileID else { return }
        if let index = profiles.firstIndex(where: { $0.id == id }) { profiles[index].docks = docks }
        do {
            let data = try JSONEncoder().encode(ProfileConfiguration(profiles: profiles, activeID: id, hideFullscreen: hideFullscreen))
            try data.write(to: location.deletingLastPathComponent().appendingPathComponent("profiles.json"), options: .atomic)
        } catch { self.error = "Could not save profiles: \(error.localizedDescription)" }
    }
    func switchProfile(_ id: UUID) {
        guard !layoutLocked,!safeMode,id != activeProfileID, let next = profiles.first(where: { $0.id == id }) else { return }
        saveProfiles()
        activeProfileID = id
        arranging = false
        draggingItemID = nil
        docks = next.docks
        selectedID = docks.first?.id
        clearHistory()
    }
    func cycleProfile() {
        guard !profiles.isEmpty else { return }
        let current = profiles.firstIndex { $0.id == activeProfileID } ?? 0
        switchProfile(profiles[(current + 1) % profiles.count].id)
    }
}

enum FullscreenDetection {
    static func activeDisplayIDs() -> Set<CGDirectDisplayID> {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier != "com.odock.app",
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        var displays: Set<CGDirectDisplayID> = []
        for window in windows {
            guard window[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { continue }
            for screen in NSScreen.screens {
                guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else { continue }
                let display = CGDisplayBounds(id)
                if abs(rect.minX - display.minX) <= 2 && abs(rect.minY - display.minY) <= 2 && rect.width >= display.width - 2 && rect.height >= display.height - 2 { displays.insert(id) }
            }
        }
        return displays
    }
}
