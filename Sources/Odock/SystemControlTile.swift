import AppKit
import SwiftUI
import CoreAudio

enum OutputAudio {
    static func device() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr, device != 0 else { return nil }
        return device
    }
    static func channels(_ device: AudioDeviceID) -> [UInt32] {
        for elements: [UInt32] in [[0], [1, 2]] {
            if elements.allSatisfy({ element in
                var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
                return AudioObjectHasProperty(device, &address)
            }) { return elements }
        }
        return []
    }
    static func volume() -> Double? {
        guard let device = device() else { return nil }
        let elements = channels(device)
        guard !elements.isEmpty else { return nil }
        var total: Float32 = 0
        for element in elements {
            var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            var size = UInt32(MemoryLayout<Float32>.size)
            var value: Float32 = 0
            guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
            total += value
        }
        return Double(total) / Double(elements.count)
    }
    static func setVolume(_ value: Double) -> Bool {
        guard let device = device() else { return false }
        let elements = channels(device)
        guard !elements.isEmpty else { return false }
        return elements.map { element -> Bool in
            var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            var writable = DarwinBoolean(false)
            guard AudioObjectIsPropertySettable(device, &address, &writable) == noErr, writable.boolValue else { return false }
            var volume = Float32(min(1, max(0, value)))
            return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume) == noErr
        }.allSatisfy { $0 }
    }
}

struct SystemControlTile: View {
    let item: DockItem
    let dock: DockConfiguration
    let scale: CGFloat
    let hovered: Bool
    let presentation: DockPresentationState
    @ViewState private var showing = false
    private var kind: SystemControlKind { SystemControlKind(rawValue: item.target) ?? .controls }
    var body: some View {
        let size = dock.iconSize
        let tileStyle = dock.controlTileStyle ?? "soft"
        let tileOpacity = dock.controlTileOpacity ?? 0.045
        Button { showing.toggle() } label: {
            Image(systemName: kind.symbol).font(.system(size: size * 0.39))
                .modifier(DockHoverScale(scale: scale, edge: dock.edge, size: dock.iconSize, inset: dock.surfacePadding ?? 10))
                .frame(width: size + 4, height: size + 4)
                .background(.primary.opacity(tileStyle == "bare" ? 0 : hovered || showing ? 0.12 : tileStyle == "outline" ? 0 : tileOpacity), in: RoundedRectangle(cornerRadius: min(14, size / 4)))
                .overlay(RoundedRectangle(cornerRadius: min(14, size / 4)).strokeBorder(.primary.opacity(tileStyle == "bare" ? 0 : tileStyle == "outline" ? 0.25 : 0.06)))
                .contentShape(Rectangle())
        }.buttonStyle(DockPressStyle())
        .popover(isPresented: $showing) {
            if kind == .wifi { WiFiPanel() }
            else { SystemControlPanel(kind: kind) }
        }
        .onChange(of: showing) { _, value in presentation.setDetail(value, for: item.id) }
        .onReceive(presentation.dismissDetails) { showing = false }
        .onReceive(presentation.activations) { id in
            if id == item.id { showing.toggle() }
        }
        .onDisappear { presentation.setDetail(false, for: item.id) }
    }
}

struct SystemControlPanel: View {
    let kind: SystemControlKind
    @ViewState private var showingWiFi = false
    @ViewState private var volume: Double = 0
    @ViewState private var available = false
    @ViewState private var failure: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(kind.title, systemImage: kind.symbol).font(.headline)
            if kind == .controls || kind == .media {
                HStack {
                    Text("Playback").font(.caption)
                    Spacer()
                    keyButton("Previous", symbol: "backward.end.fill", code: 18)
                    keyButton("Play / Pause", symbol: "playpause.fill", code: 16)
                    keyButton("Next", symbol: "forward.end.fill", code: 17)
                }
            }
            if kind == .controls || kind == .display {
                HStack {
                    Label("Display brightness", systemImage: "sun.max").font(.caption)
                    Spacer()
                    keyButton("Dim display", symbol: "minus", code: 3)
                    keyButton("Brighten display", symbol: "plus", code: 2)
                }
            }
            if kind == .controls || kind == .keyboardBrightness {
                HStack {
                    Label("Keyboard brightness", systemImage: "keyboard").font(.caption)
                    Spacer()
                    keyButton("Dim keyboard", symbol: "minus", code: 22)
                    keyButton("Brighten keyboard", symbol: "plus", code: 21)
                }
            }
            if kind == .controls || kind == .sound {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Label("Output volume", systemImage: "speaker.wave.2.fill"); Spacer(); Text("\(Int(volume * 100))%") }
                    Slider(value: Binding(get: { volume }, set: { value in
                        if OutputAudio.setVolume(value) { volume = value; failure = nil }
                        else { failure = "This output’s volume is controlled by its hardware. Use Sound settings."; refresh() }
                    }), in: 0...1).disabled(!available)
                    if !available { Text("Volume control is unavailable for this audio output.").font(.caption).foregroundStyle(.secondary) }
                }
            }
            if kind == .controls {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(SystemControlKind.allCases.filter { $0 != .controls }) { control in
                        Button {
                            if control == .wifi { showingWiFi = true } else { open(control) }
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Label(control.title, systemImage: control.symbol).font(.caption.weight(.medium))
                                Text(control == .wifi ? "Networks & switch" : "Open settings ↗").font(.caption2).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, minHeight: 42, alignment: .leading).padding(8)
                        }.buttonStyle(.bordered)
                    }
                }
            } else {
                Text("Configure \(kind.title.lowercased()) in its macOS settings panel.").font(.caption).foregroundStyle(.secondary)
                Button("Open \(kind.title) settings ↗") { open(kind) }.buttonStyle(.borderedProminent)
            }
            if let failure { Text(failure).font(.caption).foregroundStyle(.orange) }
            Text("Media and brightness buttons send macOS hardware-key commands and require Accessibility access. Availability depends on your keyboard, display, and active player.")
                .font(.caption2).foregroundStyle(.secondary)
        }.padding(18).frame(width: 360).background(DockTheme.canvas).tint(DockTheme.accent).preferredColorScheme(.dark)
        .onAppear { refresh() }
        .popover(isPresented: $showingWiFi) { WiFiPanel() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in refresh() }
    }
    private func refresh() {
        let current = OutputAudio.volume()
        available = current != nil
        if let current { volume = current }
    }
    private func open(_ control: SystemControlKind) {
        if !NSWorkspace.shared.open(control.settingsURL) { failure = "Could not open settings. Open System Settings from the Apple menu." }
    }
    private func keyButton(_ name: String, symbol: String, code: Int) -> some View {
        Button {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            guard AXIsProcessTrustedWithOptions(options) else {
                failure = "Enable Odock in Privacy & Security → Accessibility to use hardware-key controls."
                return
            }
            // NX_KEYTYPE values are defined by IOKit/hidsystem/ev_keymap.h.
            for state in [0xA, 0xB] {
                guard let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                    modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
                    windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | (state << 8), data2: -1)?.cgEvent else {
                    failure = "Could not send this system key."; return
                }
                event.post(tap: .cghidEventTap)
            }
            failure = nil
        } label: { Image(systemName: symbol).frame(width: 25, height: 23) }.help(name).accessibilityLabel(name)
    }
}
