import Foundation
import Combine

@MainActor
final class FocusTimer: ObservableObject {
    private static var sessions: [UUID: FocusTimer] = [:]
    static func session(for item: DockItem) -> FocusTimer {
        if let existing = sessions[item.id] { return existing }
        let timer = FocusTimer()
        timer.configure(minutes: item.focusMinutes ?? 25)
        sessions[item.id] = timer
        return timer
    }
    @Published var deadline: Date?
    @Published var remaining: TimeInterval = 25 * 60
    private var configuredMinutes: Int?
    func configure(minutes: Int) {
        guard configuredMinutes != minutes else { return }
        configuredMinutes = minutes
        reset(minutes: minutes)
    }
    func seconds(at date: Date) -> Int { max(0, Int((deadline.map { $0.timeIntervalSince(date) } ?? remaining).rounded(.up))) }
    func toggle(minutes: Int) {
        if let deadline, deadline <= Date() { reset(minutes: minutes) }
        if let deadline { remaining = max(0, deadline.timeIntervalSinceNow); self.deadline = nil }
        else { if remaining <= 0 { remaining = TimeInterval(minutes * 60) }; deadline = Date().addingTimeInterval(remaining) }
    }
    func reset(minutes: Int) { deadline = nil; remaining = TimeInterval(minutes * 60) }
}

