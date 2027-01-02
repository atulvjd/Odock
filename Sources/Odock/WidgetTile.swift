import SwiftUI

enum DockWidget: String, CaseIterable, Identifiable {
    case player, forecast, traffic, power, usage, transfers, feed, assistant, github, project, activity, events, reminders, dropShelf, clock, calendar, uptime, spotify, battery, storage, systemLoad, notes, clipboard, focusTimer, worldClock, monthCalendar, memory
    var id: String { rawValue }
    var title: String { if self == .player {return "Now Playing"}; if self == .feed {return "Custom JSON widget"}; if self == .assistant {return "Up next"}; return self == .github ? "GitHub" : self == .events ? "Upcoming Events" : self == .dropShelf ? "Drop Shelf" : self == .focusTimer ? "Focus Timer" : self == .worldClock ? "World Clock" : self == .monthCalendar ? "Month Calendar" : self == .notes ? "Quick Notes" : self == .clipboard ? "Clipboard History" : self == .systemLoad ? "System load" : self == .spotify ? "Spotify" : rawValue.capitalized }
}

struct WidgetTile: View {
    let item: DockItem
    let size: CGFloat
    var tileSize: CGSize? = nil
    var opened: (Bool) -> Void = { _ in }

    var body: some View {
        let dimensions = tileSize ?? CGSize(width: size * 2.6 + 20, height: size + 4)
        let kind = DockWidget(rawValue: item.target) ?? .clock
        Group {
        if [.player,.forecast,.traffic,.power,.usage,.transfers,.feed,.assistant].contains(kind) {
            LivePanel(kind:kind,size:dimensions).frame(width:dimensions.width,height:dimensions.height).clipped()
        } else if kind == .activity { ResourceGraphs(compact:true).frame(width:dimensions.width,height:dimensions.height) }
        else if kind == .github || kind == .project { DeveloperWidget(kind:kind).frame(width:dimensions.width,height:dimensions.height) }
        else if [.events, .reminders, .dropShelf].contains(kind) { UtilityWidget(kind: item.target, dimensions: dimensions) }
        else if [.focusTimer, .worldClock, .monthCalendar, .memory].contains(kind) { ExtraWidget(item: item, dimensions: dimensions) }
        else if kind == .notes || kind == .clipboard { ProductivityWidget(kind: kind, tileSize: dimensions, opened: opened) }
        else if kind == .spotify { SpotifyWidget(tileSize: dimensions) }
        else if [.battery, .storage, .systemLoad].contains(kind) { StatusWidget(kind: kind, tileSize: dimensions) }
        else {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 3) {
                switch DockWidget(rawValue: item.target) ?? .clock {
                case .clock:
                    Text(context.date, style: .time).font(.system(size: size * 0.43, weight: .semibold, design: .rounded))
                    Text(context.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.system(size: size * 0.21)).foregroundStyle(.secondary)
                case .calendar:
                    HStack(spacing: 8) {
                        Text(context.date.formatted(.dateTime.day())).font(.system(size: size * 0.6, weight: .medium, design: .rounded))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.date.formatted(.dateTime.weekday(.wide))).foregroundStyle(.orange)
                            Text(context.date.formatted(.dateTime.month(.abbreviated).year())).foregroundStyle(.secondary)
                        }.font(.system(size: size * 0.2, weight: .medium))
                    }
                case .player,.forecast,.traffic,.power,.usage,.transfers,.feed,.assistant,.github, .project, .activity, .events, .reminders, .dropShelf, .spotify, .battery, .storage, .systemLoad, .notes, .clipboard, .focusTimer, .worldClock, .monthCalendar, .memory: EmptyView()
                case .uptime:
                    let minutes = Int(ProcessInfo.processInfo.systemUptime / 60)
                    Text("\(minutes / 60)h \(minutes % 60)m").font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    Label("System uptime", systemImage: "timer").font(.system(size: size * 0.2)).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .padding(.horizontal, 8)
            .frame(width: tileSize?.width ?? size * 2.6 + 20, height: tileSize?.height ?? size + 4, alignment: .center)
            .minimumScaleFactor(0.6)
            .clipped()
            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
        }
        }
        }
        .help(item.name)
        .accessibilityLabel(item.name)
    }
}
