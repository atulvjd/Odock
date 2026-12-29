import Foundation
import SQLite3

@main
struct ModelChecks {
    @MainActor static func checkMacDock(in directory: URL) throws {
        let test = directory.appendingPathComponent("Mac Dock Fixtures")
        try FileManager.default.createDirectory(at: test, withIntermediateDirectories: true)
        func file(_ name: String) throws -> [String: Any] {
            let path = test.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
            return ["tile-type": "file-tile", "tile-data": ["file-data": ["_CFURLString": path.absoluteString]]]
        }
        let a = try file("One App.app"), b = try file("Two.app"), c = try file("Recent.app")
        let missing: [String: Any] = ["tile-type":"file-tile", "tile-data":["file-label":"Missing"]]
        let link: [String: Any] = ["tile-type":"url-tile", "tile-data":["url":["_CFURLString":"https://example.org/docs"]]]
        var values: [String: Any] = [
            "orientation":"left", "tilesize":42, "largesize":63, "magnification":true,
            "autohide":true, "show-process-indicators":false, "launchanim":false,
            "persistent-apps":[a,b,missing], "persistent-others":[try file("Downloads"), link],
            "recent-apps":[a,c], "autohide-delay":-1, "autohide-time-modifier":0
        ]
        precondition(MacDockSnapshot([:]) == nil)
        let first = MacDockSnapshot(values)!
        precondition(first.skipped == ["Missing"])
        var options = MacDockLink()
        let mirror = first.configuration(options)
        precondition(mirror.edge == .left && mirror.iconSize == 42 && mirror.magnification == 1.5)
        precondition(!mirror.showRunningIndicators && mirror.automaticallyHides && !mirror.animatesAppLaunch)
        precondition(mirror.revealDelay == 0 && mirror.animationStyle == .instant)
        precondition(mirror.items.map(\.name) == ["Finder", "One App", "Two", "", "Recent", "", "Downloads", "example.org", "Trash"])
        precondition(first.configuration(options, updating: mirror) == mirror)
        let decoded = try JSONDecoder().decode(DockConfiguration.self, from: JSONEncoder().encode(mirror))
        precondition(decoded == mirror)
        let running = DockItem(name: "Extra", kind: .application, target: "/Applications/Extra.app")
        let withRunning = mirror.includingOpenApps([mirror.items[1], running, running])
        precondition(withRunning.items.count == mirror.items.count + 1 && withRunning.items[3] == running)
        options.hiddenApps = [URL(fileURLWithPath: mirror.items[1].target).resolvingSymlinksInPath().path]
        let filtered = first.configuration(options).includingOpenApps([mirror.items[1]])
        precondition(!filtered.items.contains { $0.name == "One App" })
        options.hiddenApps = []
        options.edgeOverride = .top
        options.includeRecents = false
        options.includeOthers = false
        options.includeTrash = false
        options.allDisplays = true
        let limited = first.configuration(options)
        precondition(limited.edge == .top && limited.screenIndex == -1 && limited.items.count == 3)

        let model = DockStore(location: test.appendingPathComponent("configuration.json"))
        let document = test.appendingPathComponent("document.txt")
        try Data("Odock".utf8).write(to: document)
        precondition(DockDocumentDrop.accepts([document], on: mirror.items[1]))
        precondition(!DockDocumentDrop.accepts([document], on: mirror.items.last!))
        precondition(!DockDocumentDrop.accepts([test], on: mirror.items[1]))
        precondition(!DockDocumentDrop.accepts([document, URL(string: "https://example.org")!], on: mirror.items[1]))
        let original = model.docks
        model.docks.append(mirror)
        model.selectedID = mirror.id
        let edits = model.undoStack.count
        values["persistent-apps"] = [b,a]
        values["orientation"] = "right"
        let changed = MacDockSnapshot(values)!
        model.updateMirrors(from: changed)
        precondition(model.undoStack.count == edits && model.docks[0] == original[0])
        precondition(model.docks.last?.edge == .right && model.docks.last?.items[1].id == mirror.items[2].id)
        let refreshed = model.docks
        model.insertDropped([URL(string:"https://example.org")!], into: mirror.id)
        precondition(model.docks == refreshed)
        model.docks[1].macDock = nil
        let independent = model.docks
        model.updateMirrors(from: first)
        precondition(model.docks == independent)
        model.undoLayout()
        precondition(model.docks == refreshed && model.selectedID == mirror.id)
        model.undoLayout()
        precondition(model.docks == original)
        var strip = mirror
        strip.edge = .bottom
        strip.items = (1...22).map { DockItem(name:"Item \($0)", kind:.application, target:"/\($0)") }
        let ids = strip.items.map(\.id)
        let screen = CGRect(x: -1600, y: -200, width: 1600, height: 900)
        for edge in Edge.allCases {
            strip.edge = edge
            strip.reserveEdge = edge
            let frame = strip.usableFrame(screen: screen, visible: screen)
            let clearance = strip.iconSize * strip.magnification + 26
            switch edge {
            case .left: precondition(frame.minX == screen.minX + clearance)
            case .right: precondition(frame.maxX == screen.maxX - clearance)
            case .bottom: precondition(frame.minY == screen.minY + clearance)
            case .top: precondition(frame == screen)
            }
            precondition(strip.usableFrame(screen: screen, visible: frame) == frame)
            strip.reserveEdge = nil
            precondition(strip.usableFrame(screen: screen, visible: screen) == screen)
            let limit = edge.vertical ? CGSize(width: 300, height: 830) : CGSize(width: 830, height: 300)
            let fitted = DockPages(dock: strip, limit: limit)
            precondition(fitted.pages.count == 1 && fitted.pages[0].dock.iconSize < strip.iconSize)
            precondition(fitted.pages[0].grid.placements.map(\.id) == ids)
            precondition(fitted.size.height <= limit.height && fitted.size.width <= limit.width)
            precondition(edge.vertical ? fitted.pages[0].grid.columns == 1 : fitted.pages[0].grid.rows == 1)
            let grid = fitted.pages[0].grid
            for focus in [0, 1, 10, 20, 21] {
                let zoom = grid.stripPositions(hovered: ids[focus], amount: 1.5, neighbors: 2)
                precondition(zoom[ids[focus]]!.offset == .zero && zoom[ids[focus]]!.scale > 1)
                let box = grid.frame(for: grid.placements[focus])
                let pointer = CGPoint(x: box.midX + box.width * 0.25, y: box.midY + box.height * 0.25)
                let moving = grid.stripPositions(hovered: ids[focus], amount: 1.5, neighbors: 2, pointer: pointer)
                precondition(moving[ids[focus]]!.scale > 1 && moving[ids[focus]]!.scale < zoom[ids[focus]]!.scale)
                var end: CGFloat = -grid.surfacePadding - 6
                for placement in grid.placements {
                    let frame = grid.frame(for: placement)
                    let pos = zoom[placement.id]!
                    let center = edge.vertical ? frame.midY + pos.offset.height : frame.midX + pos.offset.width
                    let radius = fitted.pages[0].dock.iconSize * pos.scale / 2
                    precondition(center - radius >= end - 0.001)
                    end = center + radius
                }
                precondition(end <= (edge.vertical ? grid.contentSize.height : grid.contentSize.width) + grid.surfacePadding + 6)
            }
            precondition(grid.stripPositions(hovered: nil, amount: 1.5, neighbors: 2).isEmpty)
            let tiny = DockPages(dock: strip, limit: CGSize(width: 300, height: 300))
            precondition(tiny.pages.count > 1 && tiny.pages.flatMap { $0.dock.items.map(\.id) } == ids)
        }
        print("Passed Mac Dock parsing, mirror refresh, independent copy, undo and four-edge strip fitting.")
    }

    @MainActor static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("odock-check-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try checkMacDock(in: directory)
        let history = directory.appendingPathComponent("History")
        var db: OpaquePointer?
        precondition(sqlite3_open(history.path, &db) == SQLITE_OK)
        let fixture = """
        CREATE TABLE urls(id INTEGER, url TEXT, hidden INTEGER);
        CREATE TABLE visits(url INTEGER, visit_time INTEGER, transition INTEGER);
        INSERT INTO urls VALUES (1,'https://example.com/search?q=test',0),
          (2,'https://www.example.com/page',0),(3,'https://other.org/',0),
          (4,'https://login.example.com/',0),(5,'https://old.org/',0);
        INSERT INTO visits VALUES (1,11644471600000000,0),(2,11644472600000000,0),
          (3,11644473500000000,0),(3,11644473500000001,0),
          (4,11644473500000000,0),(5,1000,0);
        """
        precondition(sqlite3_exec(db, fixture, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
        let sites = try UsageRanking.websites(at: history, now: Date(timeIntervalSince1970: 0))
        precondition(sites.map(\.target) == ["https://www.example.com/", "https://other.org/"])
        var initial = AutomaticSource.brave.merge(sites, into: [])
        initial[1].favorite = true
        let manual = DockItem(name: "Manual", kind: .website, target: "https://manual.org/")
        let merged = AutomaticSource.brave.merge(sites, into: initial + [manual])
        precondition(merged == [initial[1], manual, initial[0]])
        precondition(AutomaticSource.brave.merge([sites[1]], into: merged) == [initial[1], manual])
        precondition(UpdateChecker.isNewer("v1.11.0", than: "1.9.0"))
        precondition(!UpdateChecker.isNewer("v1.9.0", than: "1.10.0"))
        precondition(!UpdateChecker.isNewer("v1.11.0", than: "1.11.0"))
        precondition(!UpdateChecker.isNewer("v2.0.0-beta", than: "1.11.0"))
        let file = directory.appendingPathComponent("configuration.json")
        let productivityURL = directory.appendingPathComponent("productivity")
        let productivity = ProductivityStore(directory: productivityURL)
        let noteID = productivity.addNote()
        productivity.updateNote(noteID, text: "A thought\nSecond line")
        let restoredNotes = ProductivityStore(directory: productivityURL)
        precondition(restoredNotes.notes.first?.text == "A thought\nSecond line")
        precondition(restoredNotes.notes.first?.title == "A thought")
        precondition(!productivity.monitoring)
        for index in 0..<60 { productivity.record("Clip \(index)") }
        precondition(productivity.history.count == 50)
        productivity.record("Clip 20")
        precondition(productivity.history.count == 50 && productivity.history.first?.text == "Clip 20")
        let pin = productivity.history[0].id
        productivity.pin(pin)
        for i in 1...60 { productivity.record("New \(i)") }
        productivity.record("Clip 20")
        precondition(productivity.history[0].id == pin && productivity.history[0].pinned)
        productivity.record("   ")
        productivity.record(String(repeating: "x", count: 100001))
        precondition(productivity.history.count == 50)
        precondition(ProductivityStore(directory: productivityURL).history.isEmpty, "Clipboard history must not persist")
        productivity.clearHistory()
        precondition(productivity.history.isEmpty)
        productivity.deleteNote(noteID)
        precondition(ProductivityStore(directory: productivityURL).notes.isEmpty)

        let editing = DockStore(location: directory.appendingPathComponent("editing/configuration.json"))
        let editID = editing.docks[0].id
        editing.docks[0].items = []
        let website = URL(string: "https://example.com")!
        editing.insertDropped([website, website], into: editID)
        precondition(editing.docks[0].items.count == 1, "Duplicate drops should not duplicate shortcuts")
        editing.insertDropped([URL(fileURLWithPath: directory.path)], into: editID)
        precondition(editing.docks[0].items.count == 2)
        let moved = editing.docks[0].items[1].id
        editing.insertDropped([URL(string: "odock-item://move/\(moved)")!], into: editID, before: editing.docks[0].items[0].id)
        precondition(editing.docks[0].items[0].id == moved, "Dragging should reorder the existing item")
        editing.docks[0].items.append(DockItem(name: "Clock", kind: .widget, target: "clock"))
        let widgetID = editing.docks[0].items.last!.id
        editing.resizeWidget(widgetID, dockID: editID, columns: 9, rows: 0)
        precondition(editing.docks[0].items.last!.columnSpan == 4 && editing.docks[0].items.last!.rowSpan == 1)
        let widgetBeforeMove = editing.docks[0].items.last!
        editing.addDock()
        let targetDockID = editing.docks[1].id
        editing.toggleFavorite(widgetID, in: editID)
        editing.moveItem(widgetID, from: editID, to: targetDockID)
        precondition(editing.docks[1].items.last?.favorite == true)
        let savedFavorites = try JSONDecoder().decode(DockBackup.self, from: editing.backupData())
        let active = savedFavorites.configuration.profiles.first { $0.id == editing.activeProfileID }
        precondition(active?.docks[1].items.last?.favorite == true)
        editing.undoLayout()
        precondition(editing.docks[0].items.last?.id == widgetID)
        editing.undoLayout()
        precondition(editing.docks[0].items.last == widgetBeforeMove)
        let anchor = DockItem(name: "Anchor", kind: .website, target: "https://example.org")
        editing.docks[1].items = [anchor]
        editing.insertDropped([URL(string: "odock-item://move/\(widgetID)")!], into: targetDockID, before: anchor.id)
        precondition(!editing.docks[0].items.contains { $0.id == widgetID })
        precondition(editing.docks[1].items[0] == widgetBeforeMove, "Cross-dock moves must preserve the original item and span")
        precondition(editing.docks[1].items[1].id == anchor.id)
        let afterMove = editing.docks
        editing.insertDropped([URL(string: "odock-item://move/\(UUID())")!], into: targetDockID)
        precondition(editing.docks == afterMove, "Unknown internal drags must not create items or remove data")
        editing.insertDropped([URL(string: "odock-item://move/\(widgetID)")!], into: editID)
        precondition(editing.docks[0].items.last == widgetBeforeMove)
        precondition(!editing.docks[1].items.contains { $0.id == widgetID })
        precondition(DockStore(location: directory.appendingPathComponent("editing/configuration.json")).docks == editing.docks)
        var suggestion = DockItem(name: "Suggested", kind: .website, target: "https://suggestion.example/")
        suggestion.automaticItem = true
        editing.docks[0].items.append(suggestion)
        editing.moveItem(suggestion.id, from: editID, to: targetDockID)
        precondition(editing.docks[1].items.last?.automaticItem == nil)
        editing.undoLayout()
        precondition(editing.docks[0].items.last == suggestion)
        editing.insertDropped([URL(string: "odock-item://move/\(suggestion.id)")!], into: targetDockID)
        precondition(editing.docks[1].items.last?.automaticItem == nil)
        precondition(AutomaticSource.brave.merge(sites, into: editing.docks[1].items).contains { $0.id == suggestion.id })
        let profileURL = directory.appendingPathComponent("profile-test/configuration.json")
        let profileStore = DockStore(location: profileURL)
        precondition(profileStore.profiles.count == 3)
        let personal = profileStore.activeProfileID!
        let work = profileStore.profiles[1].id
        profileStore.docks[0].name = "Personal layout"
        profileStore.switchProfile(work)
        profileStore.docks[0].name = "Work layout"
        profileStore.hideFullscreen = true
        profileStore.switchProfile(personal)
        precondition(profileStore.docks[0].name == "Personal layout")
        profileStore.switchProfile(work)
        precondition(profileStore.docks[0].name == "Work layout")
        let restoredProfiles = DockStore(location: profileURL)
        precondition(restoredProfiles.activeProfileID == work && restoredProfiles.hideFullscreen)
        precondition(restoredProfiles.docks[0].name == "Work layout")
        let store = DockStore(location: file)
        for lengths: [CGFloat] in [[100, 150, 200], [2000, 1800, 1400], [100]] {
            let slots = DockEdgeArrangement.distribute(lengths: lengths, available: 1000, minimumGap: 24)
            let gap = slots[0].origin
            precondition(abs(1000 - slots.last!.origin - slots.last!.length - gap) < 0.001)
            for i in 1..<slots.count {
                precondition(abs(slots[i].origin - slots[i-1].origin - slots[i-1].length - 24) < 0.001)
                precondition(slots[i].origin >= slots[i-1].origin + slots[i-1].length)
            }
            precondition(gap >= 0)
        }
        let narrowGap = DockEdgeArrangement.distribute(lengths: [100, 100, 100], available: 1000, minimumGap: 8)
        let wideGap = DockEdgeArrangement.distribute(lengths: [100, 100, 100], available: 1000, minimumGap: 80)
        precondition(abs(narrowGap[1].origin - narrowGap[0].origin - narrowGap[0].length - 8) < 0.001)
        precondition(abs(wideGap[1].origin - wideGap[0].origin - wideGap[0].length - 80) < 0.001)
        precondition(DockEdgeArrangement.distribute(lengths: [], available: 1000, minimumGap: 24).isEmpty)

        let asymmetric = DockEdgeArrangement.distribute(lengths: [900, 70], available: 720, minimumGap: 8)
        precondition(asymmetric[0].length == 642 && asymmetric[1].length == 70,
                     "Smaller docks should leave unused space for larger neighbors")

        var longDock = DockConfiguration(name: "Single column", edge: .right)
        longDock.gridColumns = 1
        longDock.items = (0..<18).map { DockItem(name: "Item \($0)", kind: .file, target: "/test/\($0)") }
        longDock.items.insert(DockItem(name: "Wide widget", kind: .widget, target: "clock", columnSpan: 2, rowSpan: 3), at: 2)
        longDock.gridRows = 1
        let spacious = DockPages(dock: longDock, limit: CGSize(width: 120, height: 2000))
        precondition(spacious.pages.count == 1, "Legacy row settings must not introduce paging")
        longDock.pageRows = 4
        let limited = DockPages(dock: longDock, limit: CGSize(width: 120, height: 2000))
        precondition(limited.pages.count > 1 && limited.pages.allSatisfy { $0.grid.rows <= 4 })
        longDock.pageRows = nil
        let bounds = CGSize(width: 120, height: 300)
        let paged = DockPages(dock: longDock, limit: bounds)
        precondition(paged.jump(to: "ITEM 17", startingAt: 0)?.id == longDock.items.last?.id)
        precondition(paged.jump(to: "item 0", startingAt: paged.pages.count - 1)?.page == 0)
        precondition(paged.jump(to: "missing", startingAt: 0) == nil)
        precondition(paged.pages.count > 1 && paged.size.height <= bounds.height)
        precondition(paged.pages.flatMap { $0.grid.placements.map(\.id) } == longDock.items.map(\.id),
                     "Overflow pages must preserve every item and its order")
        for page in paged.pages {
            precondition(page.grid.columns == 1 && page.grid.panelSize.height + DockPages.navigationHeight <= bounds.height)
            precondition(page.grid.unit == DockGrid(longDock).unit, "Paging must preserve icon size")
        }
        longDock.edge = .bottom
        longDock.gridColumns = 6
        let horizontalPages = DockPages(dock: longDock, limit: CGSize(width: 150, height: 300))
        precondition(horizontalPages.pages.allSatisfy { $0.grid.columns == 6 && $0.grid.panelSize.width <= 150 },
                     "Horizontal paging must respect both the screen width and configured columns")
        precondition(horizontalPages.pages.flatMap { $0.grid.placements.map(\.id) } == longDock.items.map(\.id))
        precondition(DockSearchRank.score(query: "  café  ", name: "Cafe", metadata: "") == 0)
        precondition(DockSearchRank.score(query: "sys set", name: "System Settings", metadata: "") == 2)
        precondition(DockSearchRank.score(query: "work doc", name: "Documents", metadata: "Work dock") == 4)
        precondition(DockSearchRank.score(query: "missing", name: "Documents", metadata: "Work dock") == nil)

        var gridDock = DockConfiguration(name: "Grid", edge: .right)
        gridDock.gridColumns = 3
        gridDock.gridRows = 2
        gridDock.items = [
            DockItem(name: "Wide", kind: .widget, target: "uptime", columnSpan: 2, rowSpan: 1),
            DockItem(name: "Tall", kind: .widget, target: "calendar", columnSpan: 1, rowSpan: 2),
            DockItem(name: "App", kind: .application, target: "/Applications/Safari.app"),
            DockItem(name: "Another", kind: .application, target: "/Applications/Safari.app")
        ]
        let defaultUnit = DockGrid(gridDock).unit
        gridDock.itemGap = 24
        precondition(DockGrid(gridDock).unit == defaultUnit + 16)
        let grid = DockGrid(gridDock)
        precondition(grid.columns == 3 && grid.visibleRows == 2)
        var occupied: Set<Int> = []
        for placement in grid.placements {
            precondition(placement.column + placement.columns <= grid.columns)
            for row in placement.row..<(placement.row + placement.rows) {
                for column in placement.column..<(placement.column + placement.columns) {
                    precondition(occupied.insert(row * grid.columns + column).inserted, "Grid items must never overlap")
                }
            }
        }
        precondition(grid.placements[0].columns == 2 && grid.placements[1].rows == 2)
        let restoredGrid = try JSONDecoder().decode(DockConfiguration.self, from: JSONEncoder().encode(gridDock))
        precondition(restoredGrid == gridDock, "Grid settings and item spans must persist")
        gridDock.gridColumns = 1
        precondition(DockGrid(gridDock).placements.allSatisfy { $0.columns == 1 }, "Oversized widget spans must fit a narrow grid")

        gridDock.gridColumns = 3
        gridDock.items = [DockItem(name: "Before", kind: .widget, target: "clock", columnSpan: 2, rowSpan: 2),
                          DockItem(name: "Work", kind: .separator, target: ""),
                          DockItem(name: "After", kind: .widget, target: "worldClock")]
        let categories = DockGrid(gridDock)
        precondition(categories.placements[1].columns == 3, "Vertical separators must span the dock")
        precondition(categories.placements[1].row >= 2, "Dividers must follow the preceding category")
        precondition(categories.placements[2].row > categories.placements[1].row, "Items must stay after their category divider")
        let restoredCategories = try JSONDecoder().decode(DockConfiguration.self, from: JSONEncoder().encode(gridDock))
        precondition(restoredCategories == gridDock)
        gridDock.edge = .bottom
        gridDock.gridColumns = 8
        gridDock.items[0].rowSpan = 1
        let horizontalCategories = DockGrid(gridDock)
        precondition(horizontalCategories.placements[1].row == 0, "Horizontal dividers must remain inline when space is available")
        precondition(horizontalCategories.placements[2].column > horizontalCategories.placements[1].column, "Horizontal categories must retain their item order")

        var polished = DockConfiguration(name: "Polished", edge: .left)
        polished.gridColumns = 1
        let first = DockItem(name: "First", kind: .website, target: "https://example.org")
        let second = DockItem(name: "Second", kind: .application, target: "/Applications/Test.app")
        var line = DockItem(name: "", kind: .separator, target: "")
        line.separatorThickness = 2
        let third = DockItem(name: "Third", kind: .shortcut, target: "")
        polished.items = [first, second, line, third]
        let legacyGrid = DockGrid(polished)
        precondition(legacyGrid.frame(for: legacyGrid.placements[2]).height == polished.iconSize + 4)
        polished.groupSpacing = 6
        var polishedGrid = DockGrid(polished)
        precondition(polishedGrid.frame(for: polishedGrid.placements[2]).height == 8)
        precondition(polishedGrid.panelSize.height == legacyGrid.panelSize.height - 40)
        line.separatorSpacing = 14
        polished.items[2] = line
        polishedGrid = DockGrid(polished)
        precondition(polishedGrid.frame(for: polishedGrid.placements[2]).height == 16, "Individual dividers must override dock spacing")
        precondition(polishedGrid.focus(from: second.id, toward: .down) == third.id, "Keyboard focus must skip plain dividers")
        let firstCell = polishedGrid.frame(for: polishedGrid.placements[0])
        precondition(polishedGrid.icon(at: CGPoint(x: firstCell.midX, y: firstCell.midY)) == first.id)
        precondition(polishedGrid.icon(at: CGPoint(x: firstCell.midX, y: firstCell.maxY + 1)) == nil, "The item gap must stay outside the hit target")
        let magnification = polishedGrid.magnification(for: polishedGrid.placements[1], hovered: first.id, amount: 1.4, neighbors: 1)
        precondition(abs(magnification - 1.2) < 0.001)
        precondition(polishedGrid.magnification(for: polishedGrid.placements[3], hovered: second.id, amount: 1.4, neighbors: 3) == 1,
                     "Hover must not carry through a divider")
        polished.displayOverrides["monitor"] = DockDisplayOverrides(iconSize: 58, offset: 110, revealDelay: 0.7)
        precondition(polished.onDisplay("monitor").iconSize == 58 && polished.onDisplay("monitor").offset == 110
                     && polished.onDisplay("monitor").revealDelay == 0.7 && polished.onDisplay("other") == polished)
        let restoredPolish = try JSONDecoder().decode(DockConfiguration.self, from: JSONEncoder().encode(polished))
        precondition(restoredPolish == polished)
        polished.edge = .bottom
        polished.gridColumns = 4
        let inline = DockGrid(polished)
        precondition(inline.frame(for: inline.placements[2]).width == 16)
        polished.items += [DockItem(name: "Wide", kind: .widget, target: "clock", columnSpan: 4)]
        let shared = DockGrid(polished)
        precondition(shared.frame(for: shared.placements[4]).width >= 4 * (polished.iconSize + 4), "A shared divider track must preserve widget size")
        let narrow = DockPages(dock: polished, limit: CGSize(width: 200, height: 400))
        precondition(narrow.size.width <= 200 && narrow.pages.allSatisfy { $0.grid.panelSize.width <= 200 })
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let popup = CGSize(width: 300, height: 220)
        precondition(DockPopoverPlacement.side(for: .top, anchor: CGRect(x: 150, y: 640, width: 44, height: 44),
                                              screen: screen, size: popup) == .bottom)
        precondition(DockPopoverPlacement.side(for: .left, anchor: CGRect(x: 820, y: 240, width: 44, height: 44),
                                              screen: screen, size: popup) == .left)

        let followingDivider = DockItem(name: "Media", kind: .separator, target: "")
        let followingItem = DockItem(name: "Music", kind: .widget, target: "spotify")
        gridDock.items += [followingDivider, followingItem]
        gridDock.items[1].categoryCollapsed = true
        let collapsedGrid = DockGrid(gridDock)
        precondition(!collapsedGrid.placements.contains { $0.id == gridDock.items[2].id }, "Collapsed categories must hide their contents")
        precondition(collapsedGrid.placements.contains { $0.id == followingItem.id }, "Collapsing must stop at the next category")
        precondition(gridDock.items.count == 5, "Collapsing must preserve saved items")
        gridDock.gridColumns = 0
        let collapsedColumns = DockGrid(gridDock).columns
        gridDock.items[1].categoryCollapsed = false
        precondition(DockGrid(gridDock).columns > collapsedColumns, "Automatic dock sizing must exclude collapsed items")
        gridDock.items[2].focusMinutes = 45
        gridDock.items[2].clockZones = ["Asia/Kolkata", "America/Los_Angeles", "Europe/Paris"]
        gridDock.items[2].clock24Hour = false
        gridDock.items[2].calendarFirstWeekday = 2
        gridDock.items[2].calendarHighlightToday = false
        gridDock.items[2].refreshSeconds = 10
        let configuredDock = try JSONDecoder().decode(DockConfiguration.self, from: JSONEncoder().encode(gridDock))
        precondition(configuredDock == gridDock, "Per-widget options must round-trip without loss")
        editing.docks[0].items = gridDock.items
        editing.toggleCategory(gridDock.items[1].id, dockID: editID)
        let reloadedEditing = DockStore(location: editing.location)
        precondition(reloadedEditing.docks[0].items[1].categoryCollapsed == true, "Category state must survive restarting the app")
        editing.toggleCategory(gridDock.items[1].id, dockID: editID)
        precondition(editing.docks[0].items[1].categoryCollapsed == false)

        var focusItem = DockItem(name: "Focus", kind: .widget, target: "focusTimer")
        focusItem.focusMinutes = 45
        let firstTimer = FocusTimer.session(for: focusItem)
        let secondTimer = FocusTimer.session(for: DockItem(name: "Other", kind: .widget, target: "focusTimer"))
        precondition(firstTimer !== secondTimer, "Different widget items must have independent timers")
        precondition(firstTimer === FocusTimer.session(for: focusItem), "Mirrored widgets must share the same timer")
        precondition(firstTimer.seconds(at: Date()) == 2700)
        firstTimer.toggle(minutes: 45)
        precondition(firstTimer.deadline != nil && secondTimer.deadline == nil)
        firstTimer.toggle(minutes: 45)
        precondition(firstTimer.deadline == nil && firstTimer.remaining > 2690)
        firstTimer.deadline = Date().addingTimeInterval(-10)
        precondition(firstTimer.seconds(at: Date()) == 0)
        firstTimer.toggle(minutes: 45)
        precondition(firstTimer.seconds(at: Date()) == 2700, "Completed timers must restart with the configured duration")
        firstTimer.reset(minutes: 15)
        precondition(firstTimer.deadline == nil && firstTimer.seconds(at: Date()) == 900)
        firstTimer.configure(minutes: 45)
        precondition(firstTimer.seconds(at: Date()) == 900, "Reappearing must preserve a preset timer session")
        firstTimer.configure(minutes: 30)
        precondition(firstTimer.seconds(at: Date()) == 1800, "Saved duration changes must reset previously hidden timers")

        editing.clearHistory()
        let undoBefore = editing.docks
        editing.docks[0].items.removeLast()
        let undoAfter = editing.docks
        editing.undoLayout()
        precondition(editing.docks == undoBefore, "Undo must recover removed items")
        editing.redoLayout()
        precondition(editing.docks == undoAfter, "Redo must restore the edit")
        editing.undoLayout()
        editing.docks[0].name = "New edit"
        precondition(editing.redoStack.isEmpty, "New edits must discard redo history")
        var contextualItem = DockItem(name: "Meeting sound", kind: .systemControl, target: "sound")
        precondition(DockContext().shows(contextualItem), "Existing items must remain visible")
        contextualItem.visibility = .duringCalendarEvent
        precondition(!DockContext().shows(contextualItem))
        precondition(DockContext(inCalendarEvent: true).shows(contextualItem))
        contextualItem.visibility = .whenShelfHasFiles
        precondition(!DockContext(inCalendarEvent: true).shows(contextualItem))
        precondition(DockContext(shelfHasFiles: true).shows(contextualItem))
        let eventStart = Date(timeIntervalSince1970: 100)
        let event = DateInterval(start: eventStart, duration: 60)
        precondition(DockContext.isDuringEvent(eventStart, intervals: [event]))
        precondition(!DockContext.isDuringEvent(event.end, intervals: [event]))
        let restoredRule = try JSONDecoder().decode(DockItem.self, from: JSONEncoder().encode(contextualItem))
        precondition(restoredRule == contextualItem)

        var smartFolder = DockItem(name: "Reports", kind: .smartFolder, target: directory.path)
        smartFolder.smartFolderMode = .filter
        smartFolder.smartFolderFilter = ".pdf"
        var widgetStack = DockItem(name: "Desk widgets", kind: .widget, target: "clock", columnSpan: 3, rowSpan: 2)
        widgetStack.stackedWidgets = ["memory", "reminders"]
        let items = [smartFolder, widgetStack]
        let restoredItems = try JSONDecoder().decode([DockItem].self, from: JSONEncoder().encode(items))
        precondition(restoredItems == items, "Smart folder filters and stack order must survive export and restore")
        let stackDock = DockConfiguration(name: "Stack", edge: .top, items: [widgetStack])
        precondition(DockGrid(stackDock).placements.count == 1, "A stack must occupy one grid placement")

        var customItem = DockItem(name: "Custom", kind: .website, target: "https://example.com")
        customItem.customSymbol = "star.fill"
        customItem.customColor = "pink"
        customItem.customImage = Data([1, 2, 3])
        let restoredIcon = try JSONDecoder().decode(DockItem.self, from: JSONEncoder().encode(customItem))
        precondition(restoredIcon == customItem, "Custom icons must persist in configuration and backups")
        let backup = try editing.backupData()
        let imported = DockStore(location: directory.appendingPathComponent("imported/configuration.json"))
        try imported.importBackup(backup)
        precondition(imported.docks == editing.docks, "Backup import must restore active dock configuration")
        precondition(imported.profiles.count == editing.profiles.count)
        let beforeInvalid = imported.docks
        do { try imported.importBackup(Data("{}".utf8)); preconditionFailure("Invalid backups must fail") } catch { }
        precondition(imported.docks == beforeInvalid, "Invalid backups must not alter configuration")

        for control in SystemControlKind.allCases {
            precondition(control.settingsURL.scheme == "x-apple.systempreferences")
            precondition(!control.title.isEmpty && !control.symbol.isEmpty)
        }
        let controlItem = DockItem(name: "Sound", kind: .systemControl, target: SystemControlKind.sound.rawValue)
        let restoredControl = try JSONDecoder().decode(DockItem.self, from: JSONEncoder().encode(controlItem))
        precondition(restoredControl == controlItem)
        let iconBase = URL(string: "https://example.com/")!
        let iconHTML = "<link href='/brand.png' rel='shortcut icon'><link REL=icon href=//cdn.example.com/icon.ico><link rel=stylesheet href='/style.css'><link rel=icon href='javascript:bad'>"
        precondition(WebsiteIconCache.iconLinks(html: iconHTML, base: iconBase).map(\.absoluteString) == ["https://example.com/brand.png", "https://cdn.example.com/icon.ico"], "Favicon discovery must resolve relative and CDN URLs while ignoring non-icons and unsafe schemes")
        precondition(DockDisplays.indices(selection: -1, count: 3) == [0, 1, 2])
        precondition(DockDisplays.indices(selection: -1, count: 1) == [0])
        precondition(DockDisplays.indices(selection: -1, count: 0).isEmpty)
        precondition(DockDisplays.indices(selection: 2, count: 3) == [2])
        precondition(DockDisplays.indices(selection: 2, count: 1) == [0])
        precondition(store.docks.count == 1 && store.selectedID == store.docks[0].id, "First launch must select the starter dock")
        for _ in 0..<3 { store.addDock() }
        precondition(Set(store.docks.map(\.edge)).count == 4, "New docks should fill unused screen edges")
        store.docks[1].items = [
            DockItem(name: "Website", kind: .website, target: "https://example.com"),
            DockItem(name: "Clock", kind: .widget, target: "clock"),
            DockItem(name: "Shortcut", kind: .shortcut, target: "", keyCode: 8, option: true, shift: true, shortcutLabel: "C")
        ]
        store.docks[1].iconSize = 60
        store.docks[1].offset = 120
        store.docks[1].autoArrange = true
        store.docks[1].edgeGap = 32
        store.docks[1].dockStyle = "liquidGlass"
        store.docks[1].accentName = "cyan"
        store.docks[1].backgroundOpacity = 0.65
        store.docks[1].cornerRadius = 30
        store.docks[1].magnification = 1.35
        store.docks[1].showRunningIndicators = false
        store.docks[1].screenIndex = -1
        store.docks[1].animationStyle = .slideAndFade
        store.docks[1].revealDelay = 0.55
        store.docks[1].animationDuration = 0.6
        store.docks[1].hideDelay = 0.25
        store.docks[2].enabled = false
        var oldAppearance = try JSONSerialization.jsonObject(with: JSONEncoder().encode(store.docks[1])) as! [String: Any]
        for key in ["dockStyle", "accentName", "backgroundOpacity", "cornerRadius", "magnification", "showRunningIndicators"] { oldAppearance.removeValue(forKey: key) }
        let migratedAppearance = try JSONDecoder().decode(DockConfiguration.self, from: JSONSerialization.data(withJSONObject: oldAppearance))
        precondition(migratedAppearance.dockStyle == "glass" && migratedAppearance.backgroundOpacity == 1 && migratedAppearance.showRunningIndicators)
        precondition(migratedAppearance.items == store.docks[1].items)
        let restored = DockStore(location: file)
        precondition(restored.docks == store.docks, "All dock and action settings must survive a save and reload")
        precondition(restored.docks[1].items[2].keyLabel == "⌥⇧⌘C", "Shortcut labels must preserve their modifiers")
        for id in restored.docks.map(\.id) { restored.removeDock(id) }
        precondition(restored.docks.isEmpty && restored.selectedID == nil, "Deleting the final dock should clear selection")
        precondition(DockStore(location: file).docks.isEmpty, "An intentionally empty setup must stay empty after restart")
        checkEdgeActivation()
        var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(store.docks)) as! [[String: Any]]
        for i in legacy.indices {
            legacy[i]["autoHide"] = false
            for key in ["animationStyle", "revealDelay", "animationDuration", "hideDelay"] { legacy[i].removeValue(forKey: key) }
        }
        let migrated = try JSONDecoder().decode([DockConfiguration].self, from: JSONSerialization.data(withJSONObject: legacy))
        var expected = store.docks
        for i in expected.indices {
            expected[i].animationStyle = .slide
            expected[i].revealDelay = 0.2
            expected[i].animationDuration = 0.3
            expected[i].hideDelay = 0.15
        }
        precondition(migrated == expected, "Old settings should gain animation defaults while preserving docks and items")
        checkHoverTiming()
        let invalid = Data("invalid-json".utf8)
        try invalid.write(to: file)
        let broken = DockStore(location: file)
        precondition(broken.error != nil, "Unreadable settings should report an error")
        let preserved = try Data(contentsOf: file)
        precondition(preserved == invalid, "Unreadable settings must be preserved")
        print("Passed: screen-edge-only activation on all four edges, scrollbar drag suppression, open-dock interaction, reserved-space crossing, multiple-screen coordinates, edge reveal cancellation, timing, animation persistence, legacy migration, corrupt-file preservation.")
    }

    static func checkEdgeActivation() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let cases: [(Edge, CGRect, CGPoint, CGPoint, CGPoint, CGPoint)] = [
            (.left, CGRect(x: 4, y: 250, width: 80, height: 300), CGPoint(x: 0, y: 400), CGPoint(x: 5, y: 400), CGPoint(x: 2, y: 400), CGPoint(x: 0, y: 600)),
            (.right, CGRect(x: 916, y: 250, width: 80, height: 300), CGPoint(x: 999, y: 400), CGPoint(x: 995, y: 400), CGPoint(x: 998, y: 400), CGPoint(x: 999, y: 600)),
            (.top, CGRect(x: 350, y: 680, width: 300, height: 80), CGPoint(x: 500, y: 800), CGPoint(x: 500, y: 795), CGPoint(x: 500, y: 790), CGPoint(x: 700, y: 800)),
            (.bottom, CGRect(x: 350, y: 84, width: 300, height: 80), CGPoint(x: 500, y: 0), CGPoint(x: 500, y: 5), CGPoint(x: 500, y: 40), CGPoint(x: 700, y: 0))
        ]
        for (edge, frame, atEdge, nearEdge, corridor, outsideSegment) in cases {
            func active(_ point: CGPoint, revealed: Bool = false, paused: Bool = false, dragging: Bool = false) -> Bool {
                DockVisibility.shouldShow(mouse: point, frame: frame, screenFrame: screen, edge: edge,
                                          revealed: revealed, suspended: paused, mouseButtonDown: dragging)
            }
            let center = CGPoint(x: frame.midX, y: frame.midY)
            precondition(active(atEdge), "Touching the actual screen edge should start reveal for \(edge)")
            precondition(!active(nearEdge), "Moving near an edge or scrollbar must not reveal a hidden dock")
            precondition(!active(center), "The resting area must not activate a hidden dock")
            precondition(!active(outsideSegment), "Other parts of the same screen edge must not activate this dock")
            precondition(!active(atEdge, dragging: true), "Dragging a scrollbar at the edge must not reveal a hidden dock")
            precondition(active(center, revealed: true), "An open dock must remain usable away from the screen edge")
            precondition(active(center, revealed: true, dragging: true), "Clicking an open dock must not close it")
            precondition(active(corridor, revealed: true), "The pointer must cross reserved menu bar and system Dock space without closing an open dock")
            precondition(!active(center, revealed: true, paused: true), "Paused docks must hide")
            precondition(!active(outsideSegment, revealed: true), "Leaving the dock segment must start hiding")

            var timing = DockHoverTiming()
            precondition(!timing.update(hovered: active(atEdge), suspended: false, now: 0, revealDelay: 0.2, hideDelay: 0), "Edge contact should respect reveal delay")
            precondition(!timing.update(hovered: active(center), suspended: false, now: 0.1, revealDelay: 0.2, hideDelay: 0), "Leaving the edge early should cancel reveal, even inside the resting area")
            precondition(!timing.update(hovered: active(atEdge), suspended: false, now: 0.3, revealDelay: 0.2, hideDelay: 0), "Returning to the edge should start a full delay")
            precondition(timing.update(hovered: active(atEdge), suspended: false, now: 0.5, revealDelay: 0.2, hideDelay: 0), "Staying at the edge should reveal the dock")
            precondition(timing.update(hovered: active(center, revealed: timing.visible), suspended: false, now: 0.6, revealDelay: 0.2, hideDelay: 0), "Moving onto the revealed dock should keep it open")
        }
        let otherScreen = CGRect(x: -1200, y: -200, width: 1200, height: 1000)
        let otherDock = CGRect(x: -1196, y: 50, width: 80, height: 300)
        precondition(DockVisibility.shouldShow(mouse: CGPoint(x: -1200, y: 200), frame: otherDock, screenFrame: otherScreen, edge: .left, revealed: false, suspended: false), "Negative-origin displays must use their own physical edge")
        precondition(!DockVisibility.shouldShow(mouse: CGPoint(x: -1195, y: 200), frame: otherDock, screenFrame: otherScreen, edge: .left, revealed: false, suspended: false), "Near-edge positions must stay hidden on secondary displays too")
        precondition(!DockVisibility.shouldShow(mouse: CGPoint(x: -1201, y: 200), frame: otherDock, screenFrame: otherScreen, edge: .left, revealed: true, suspended: false), "A pointer on a neighboring display must not keep this dock open")
    }

    static func checkHoverTiming() {
        var timing = DockHoverTiming()
        func update(_ hovered: Bool, _ now: Double, paused: Bool = false) -> Bool {
            timing.update(hovered: hovered, suspended: paused, now: now, revealDelay: 0.2, hideDelay: 0.15)
        }
        precondition(!update(true, 0), "Entering should start a reveal delay")
        precondition(!update(true, 0.1), "The dock should stay hidden during the reveal delay")
        precondition(!update(false, 0.15), "Leaving early should cancel the pending reveal")
        precondition(!update(true, 0.3), "Re-entering should start a new full delay")
        precondition(!update(true, 0.4), "Time spent outside must not count towards reveal")
        precondition(update(true, 0.5), "A continuous hover should reveal after the configured delay")
        precondition(update(false, 0.6), "Leaving should start the hide delay")
        precondition(update(true, 0.7), "Re-entering before hiding should keep the dock visible")
        precondition(update(false, 0.8), "The next exit should start a fresh hide delay")
        precondition(!update(false, 0.95), "The dock should hide after the configured delay")
        precondition(!update(true, 1), "A hidden dock should wait before revealing again")
        precondition(!update(true, 1.1, paused: true), "Pausing must cancel a pending reveal")
        precondition(!update(true, 2), "Resuming must start a new hover delay")
        precondition(update(true, 2.2), "A resumed dock should reveal normally")
        precondition(!update(true, 2.3, paused: true), "Pausing a visible dock must immediately start hiding")
        var instant = DockHoverTiming()
        precondition(instant.update(hovered: true, suspended: false, now: 0, revealDelay: 0, hideDelay: 0), "Zero reveal delay should show immediately")
        precondition(!instant.update(hovered: false, suspended: false, now: 0, revealDelay: 0, hideDelay: 0), "Zero hide delay should hide immediately")
        let size = CGSize(width: 80, height: 300)
        precondition(DockMotion.hiddenOffset(edge: .left, size: size) == CGSize(width: -80, height: 0), "Left docks slide from the left")
        precondition(DockMotion.hiddenOffset(edge: .right, size: size) == CGSize(width: 80, height: 0), "Right docks slide from the right")
        precondition(DockMotion.hiddenOffset(edge: .top, size: size) == CGSize(width: 0, height: -300), "Top docks slide down from the top")
        precondition(DockMotion.hiddenOffset(edge: .bottom, size: size) == CGSize(width: 0, height: 300), "Bottom docks rise from the bottom")
    }
}
