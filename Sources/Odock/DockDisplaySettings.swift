import SwiftUI

struct DockDisplayChoice: Identifiable {
    let id: String
    let name: String
    let size: CGSize
}

struct DockDisplaySettings: View {
    @Binding var config: DockConfiguration
    let displays: [DockDisplayChoice]
    @Binding var selection: String?

    var body: some View {
        if let display = displays.first(where: { $0.id == selection }) ?? displays.first {
            DisclosureGroup("Display overrides") {
                VStack(alignment: .leading, spacing: 12) {
                    if displays.count > 1 {
                        Picker("Preview display", selection: Binding(get: { display.id }, set: { selection = $0 })) {
                            ForEach(displays) { Text($0.name).tag($0.id) }
                        }
                    } else {
                        Text(display.name).font(.caption).foregroundStyle(.secondary)
                    }
                    overrideControl("Item spacing", display: display.id, field: \.itemGap,
                                    inherited: config.itemGap, range: 0...40, step: 1, unit: "pt")
                    overrideControl("Magnification", display: display.id, field: \.zoom,
                                    inherited: config.magnification, range: 1...2, step: 0.05, unit: "×")
                    overrideControl("Icon size", display: display.id, field: \.iconSize,
                             inherited: config.iconSize, range: 28...64, step: 2, unit: "pt")
                    overrideControl("Position offset", display: display.id, field: \.offset,
                             inherited: config.offset, range: -400...400, step: 10, unit: "pt")
                        .disabled(config.autoArrange)
                    overrideControl("Reveal delay", display: display.id, field: \.revealDelay,
                             inherited: config.revealDelay, range: 0...1.5, step: 0.05, unit: "s")
                        .disabled(!config.automaticallyHides)
                }.padding(.top, 10)
            }
        }
    }

    private func overrideControl(_ title: String, display: String, field: WritableKeyPath<DockDisplayOverrides, Double?>,
                          inherited: Double, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        let value = config.displayOverrides[display]?[keyPath: field]
        return VStack(alignment: .leading, spacing: 5) {
            Toggle(title, isOn: Binding(get: { config.displayOverrides[display]?[keyPath: field] != nil }, set: { enabled in
                set(display: display, field: field, value: enabled ? inherited : nil)
            }))
            if let value {
                HStack {
                    Slider(value: Binding(get: { config.displayOverrides[display]?[keyPath: field] ?? inherited }, set: {
                        set(display: display, field: field, value: $0)
                    }), in: range, step: step).accessibilityLabel(title)
                    Text(value.formatted(.number.precision(.fractionLength(unit == "s" ? 2 : 0))) + " " + unit)
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func set(display: String, field: WritableKeyPath<DockDisplayOverrides, Double?>, value: Double?) {
        var overrides = config.displayOverrides[display] ?? DockDisplayOverrides()
        overrides[keyPath: field] = value
        config.displayOverrides[display] = overrides.isEmpty ? nil : overrides
    }
}
