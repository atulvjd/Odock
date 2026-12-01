import SwiftUI

enum DockTheme {
    static let accent = Color(red: 0.64, green: 0.60, blue: 0.96)
    static let canvas = Color(red: 0.045, green: 0.05, blue: 0.08)
    static let sidebar = Color(red: 0.065, green: 0.07, blue: 0.105)
    static let panel = Color(red: 0.095, green: 0.10, blue: 0.145)
}

struct WorkspaceMetric: View {
    let title: String
    let value: Int
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Image(systemName: symbol).foregroundStyle(DockTheme.accent)
            }
            Text("\(value)").font(.system(size: 27, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [DockTheme.panel, DockTheme.panel.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.07)))
    }
}
