import SwiftUI
import AppKit
import Darwin


struct ExtraWidget: View {
    let item: DockItem
    let dimensions: CGSize
    @ObservedObject private var timer: FocusTimer
    init(item: DockItem, dimensions: CGSize) {
        self.item = item
        self.dimensions = dimensions
        self.timer = FocusTimer.session(for: item)
    }
    var body: some View {
        TimelineView(.periodic(from: .now, by: item.target == "memory" ? max(1, item.refreshSeconds ?? 2) : 1)) { context in
            VStack(alignment: .leading, spacing: 7) {
                switch item.target {
                case "focusTimer":
                    Label("FOCUS", systemImage: "timer").font(.system(size: 9, weight: .bold)).foregroundStyle(.orange)
                    let seconds = timer.seconds(at: context.date)
                    Text(String(format: "%02d:%02d", seconds / 60, seconds % 60)).font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
                    HStack {
                        Button(timer.deadline == nil || seconds == 0 ? "Start" : "Pause") { timer.toggle(minutes: item.focusMinutes ?? 25) }
                        Button { timer.reset(minutes: item.focusMinutes ?? 25) } label: { Image(systemName: "arrow.counterclockwise") }
                    }.font(.caption2)
                    .contextMenu {
                        ForEach([5, 15, 25, 50], id: \.self) { minutes in
                            Button("\(minutes) minutes") { timer.reset(minutes: minutes) }
                        }
                    }
                case "worldClock":
                    Label("WORLD CLOCK", systemImage: "globe").font(.system(size: 9, weight: .bold)).foregroundStyle(.cyan)
                    ForEach(Array((item.clockZones ?? ["Europe/London", "America/New_York", "Asia/Tokyo"]).prefix(3).enumerated()), id: \.offset) { _, zone in
                        HStack {
                            Text(zone.split(separator: "/").last.map(String.init)?.replacingOccurrences(of: "_", with: " ") ?? zone).foregroundStyle(.secondary)
                            Spacer(minLength: 3)
                            Text(time(context.date, zone: zone)).fixedSize()
                        }.font(.system(size: 10)).monospacedDigit()
                    }
                case "monthCalendar":
                    Text(context.date.formatted(.dateTime.month(.wide).year())).font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                    let calendar = widgetCalendar
                    let start = calendar.date(from: calendar.dateComponents([.year, .month], from: context.date)) ?? context.date
                    let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
                    let days = calendar.range(of: .day, in: .month, for: context.date)?.count ?? 30
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 3) {
                        ForEach(0..<7, id: \.self) { index in
                            let weekday = (calendar.firstWeekday - 1 + index) % 7
                            Text(calendar.veryShortStandaloneWeekdaySymbols[weekday]).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
                        }
                        ForEach(0..<(offset + days), id: \.self) { index in
                            let day = index - offset + 1
                            Text(day > 0 ? "\(day)" : " ").font(.system(size: 9, weight: (item.calendarHighlightToday ?? true) && day == calendar.component(.day, from: context.date) ? .bold : .regular))
                                .frame(maxWidth: .infinity).padding(.vertical, 2)
                                .background((item.calendarHighlightToday ?? true) && day == calendar.component(.day, from: context.date) ? Color.orange.opacity(0.4) : .clear, in: Circle())
                        }
                    }
                default:
                    Label("MEMORY", systemImage: "memorychip").font(.system(size: 9, weight: .bold)).foregroundStyle(.purple)
                    let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
                    if let used = memoryUsed() {
                        Text(String(format: "%.1f GB", used)).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
                        ProgressView(value: min(used, total), total: total).tint(.purple)
                        Text("Used of \(Int(total.rounded())) GB").font(.system(size: 9)).foregroundStyle(.secondary)
                    } else {
                        Text("\(Int(total.rounded())) GB installed").font(.caption)
                        Text("Usage unavailable").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }.padding(10).frame(width: dimensions.width, height: dimensions.height)
            .background(LinearGradient(colors: [.white.opacity(0.08), .black.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 13))
            .clipped()
        }
        .onAppear { timer.configure(minutes: item.focusMinutes ?? 25) }
        .onChange(of: item.focusMinutes) { _, _ in timer.configure(minutes: item.focusMinutes ?? 25) }
    }
    private var widgetCalendar: Calendar {
        var calendar = Calendar.current
        if let first = item.calendarFirstWeekday { calendar.firstWeekday = first }
        return calendar
    }
    private func time(_ date: Date, zone: String) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: zone)
        formatter.dateFormat = item.clock24Hour == false ? "h:mm a" : "HH:mm"
        return formatter.string(from: date)
    }
    private func memoryUsed() -> Double? {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        return pages * Double(vm_kernel_page_size) / 1_073_741_824
    }
}
