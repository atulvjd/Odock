import SwiftUI

struct ModernDockPreview: View {
    let dock: DockConfiguration
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [Color(red: 0.12, green: 0.16, blue: 0.23), Color(red: 0.17, green: 0.12, blue: 0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(DockAppearance.accent(dock.accentName).opacity(0.15)).frame(width: 160, height: 160).blur(radius: 45).offset(x: 120, y: -20)
            VStack(spacing: 20) {
                HStack {
                    Label("LIVE PREVIEW", systemImage: "viewfinder").font(.system(size: 9, weight: .semibold)).tracking(1.5)
                    Spacer()
                    Text(dock.dockStyle == "liquidGlassClear" ? "Liquid Glass (Clear)" : DockSurface.isLiquidGlass(dock.dockStyle) ? "Liquid Glass" : dock.dockStyle.capitalized).font(.caption2)
                }.foregroundStyle(.white.opacity(0.5))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(dock.items.prefix(10)) { item in
                            VStack(spacing: 8) {
                                ItemIcon(item: item, size: 36)
                                Text(item.name).font(.system(size: 9)).lineLimit(1).frame(width: 66)
                            }
                        }
                        if dock.items.isEmpty {
                            Label("Your next favorite shortcut goes here", systemImage: "plus.circle.dashed").font(.callout).foregroundStyle(.secondary).padding(12)
                        }
                    }.padding(16).background(DockSurface(dock: dock)).padding(4)
                }.fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("\(Int(dock.iconSize)) px icons"); Spacer()
                    Text("\(dock.gridColumns == 0 ? "Auto" : String(dock.gridColumns)) columns · \(dock.gridRows == 0 ? "Auto" : String(dock.gridRows)) rows")
                }.font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
            }.padding(22)
        }.frame(height: 210).overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.08)))
    }
}
