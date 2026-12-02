import AppKit
import SwiftUI
import IOKit.ps

struct BatteryReading {
    var fraction: Double?
    var charging = false
    var pluggedIn = true
    static func current() -> BatteryReading {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return BatteryReading() }
        for source in sources {
            guard let value = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let capacity = value[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = value[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return BatteryReading(fraction: min(1, max(0, Double(capacity) / Double(maximum))),
                charging: value[kIOPSIsChargingKey] as? Bool ?? false,
                pluggedIn: value[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return BatteryReading()
    }
}

struct StatusWidget: View {
    let kind: DockWidget
    let tileSize: CGSize
    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { _ in
            let battery = BatteryReading.current()
            let storage = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
            let free = Double(storage?.volumeAvailableCapacityForImportantUsage ?? 0)
            let total = Double(storage?.volumeTotalCapacity ?? 0)
            let load = loadAverage()
            let fraction = kind == .battery ? battery.fraction ?? 0 : kind == .storage ? (total > 0 ? (total - free) / total : 0) : min(1, load / Double(ProcessInfo.processInfo.activeProcessorCount))
            let accent: Color = kind == .battery ? (battery.fraction ?? 1 < 0.2 ? .orange : .green) : kind == .storage ? .cyan : .purple
            let title = kind == .battery ? "BATTERY" : kind == .storage ? "STORAGE" : "SYSTEM LOAD"
            let number = kind == .battery ? battery.fraction.map { "\(Int($0 * 100))%" } ?? "AC" : kind == .storage ? (total > 0 ? "\(Int(free / 1_000_000_000)) GB" : "—") : String(format: "%.2f", load)
            let caption = kind == .battery ? (battery.fraction == nil ? "No battery" : battery.charging ? "Charging" : battery.pluggedIn ? "Plugged in" : "On battery") : kind == .storage ? "Available space" : "1 min · \(ProcessInfo.processInfo.activeProcessorCount) cores"
            Group {
                if tileSize.height > 80 {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(title).font(.system(size: 8, weight: .semibold)).tracking(1).foregroundStyle(accent)
                        HStack(spacing: 8) {
                            ZStack {
                                Circle().stroke(accent.opacity(0.15), lineWidth: 4)
                                Circle().trim(from: 0, to: fraction).stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                                Image(systemName: kind == .battery ? (battery.charging ? "bolt.fill" : "battery.100percent") : kind == .storage ? "internaldrive" : "waveform.path").font(.system(size: 13)).foregroundStyle(accent)
                            }.frame(width: 33, height: 33)
                            Text(number).font(.system(size: 20, weight: .semibold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                        }
                        Text(caption).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    }
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: kind == .battery ? "battery.100percent" : kind == .storage ? "internaldrive" : "waveform.path").foregroundStyle(accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(number).font(.system(size: 15, weight: .semibold, design: .rounded))
                            Text(caption).font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }.padding(9).frame(width: tileSize.width, height: tileSize.height)
            .background(LinearGradient(colors: [accent.opacity(0.15), .black.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(accent.opacity(0.15))).clipped()
        }
    }
    private func loadAverage() -> Double {
        var values = [Double](repeating: 0, count: 3)
        return getloadavg(&values, 3) > 0 ? values[0] : 0
    }
}
