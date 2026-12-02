import Foundation

enum SystemControlKind: String, CaseIterable, Identifiable {
    case controls, wifi, bluetooth, airdrop, focus, display, sound, media, mirroring, stageManager, appearance, keyboard, keyboardBrightness, accessibility, battery, vpn
    var id: String { rawValue }
    var title: String {
        switch self {
        case .controls: return "System controls"
        case .wifi: return "Wi-Fi"
        case .bluetooth: return "Bluetooth"
        case .airdrop: return "AirDrop & Handoff"
        case .focus: return "Focus"
        case .display: return "Display & brightness"
        case .sound: return "Sound"
        case .media: return "Media playback"
        case .keyboardBrightness: return "Keyboard brightness"
        case .mirroring: return "Screen mirroring"
        case .stageManager: return "Stage Manager"
        case .appearance: return "Appearance"
        case .keyboard: return "Keyboard"
        case .accessibility: return "Accessibility"
        case .battery: return "Battery"
        case .vpn: return "VPN"
        }
    }
    var symbol: String {
        switch self {
        case .controls: return "switch.2"
        case .wifi: return "wifi"
        case .bluetooth: return "antenna.radiowaves.left.and.right"
        case .airdrop: return "airplayaudio"
        case .focus: return "moon.fill"
        case .display: return "sun.max.fill"
        case .sound: return "speaker.wave.2.fill"
        case .media: return "playpause.fill"
        case .keyboardBrightness: return "light.max"
        case .mirroring: return "rectangle.on.rectangle"
        case .stageManager: return "rectangle.3.group"
        case .appearance: return "circle.lefthalf.filled"
        case .keyboard: return "keyboard"
        case .accessibility: return "accessibility"
        case .battery: return "battery.100percent"
        case .vpn: return "network.badge.shield.half.filled"
        }
    }
    var settingsURL: URL {
        let identifier: String
        switch self {
        case .controls: identifier = "com.apple.ControlCenter-Settings.extension"
        case .wifi: identifier = "com.apple.wifi-settings-extension"
        case .bluetooth: identifier = "com.apple.BluetoothSettings"
        case .airdrop: identifier = "com.apple.AirDrop-Handoff-Settings.extension"
        case .focus: identifier = "com.apple.Focus-Settings.extension"
        case .display, .mirroring: identifier = "com.apple.Displays-Settings.extension"
        case .sound, .media: identifier = "com.apple.Sound-Settings.extension"
        case .stageManager: identifier = "com.apple.Desktop-Settings.extension"
        case .appearance: identifier = "com.apple.Appearance-Settings.extension"
        case .keyboard, .keyboardBrightness: identifier = "com.apple.Keyboard-Settings.extension"
        case .accessibility: identifier = "com.apple.Accessibility-Settings.extension"
        case .battery: identifier = "com.apple.Battery-Settings.extension"
        case .vpn: identifier = "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension"
        }
        return URL(string: "x-apple.systempreferences:" + identifier)!
    }
}
