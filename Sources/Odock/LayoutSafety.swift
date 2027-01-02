import Foundation

enum LayoutValidation {
  static func valid(_ docks: [DockConfiguration]) -> Bool {
    Set(docks.map(\.id)).count == docks.count
      && docks.allSatisfy { dock in
        (0...12).contains(dock.gridRows) && (0...12).contains(dock.gridColumns)
          && (16...160).contains(dock.iconSize) && (0...100).contains(dock.itemGap)
          && (0...10).contains(dock.magnification)
          && (0...100).contains(dock.magnificationNeighbors)
          && (0...100).contains(dock.recentAppCount) && (0...1000).contains(dock.pageRows ?? 1)
          && abs(dock.offset) <= 100000 && abs(dock.edgeGap) <= 1000
          && abs(dock.surfacePadding ?? 0) <= 1000 && abs(dock.groupSpacing ?? 0) <= 1000
          && Set(dock.items.map(\.id)).count == dock.items.count
          && dock.items.allSatisfy {
            (1...12).contains($0.columnSpan ?? 1) && (1...12).contains($0.rowSpan ?? 1)
          }
      }
  }
  static func check(_ config: ProfileConfiguration) throws {
    guard config.profiles.contains(where: { $0.id == config.activeID }),
      Set(config.profiles.map(\.id)).count == config.profiles.count,
      config.profiles.allSatisfy({ valid($0.docks) })
    else { throw CocoaError(.fileReadCorruptFile) }
  }
}

extension DockStore {
  var safetyFolder: URL {
    location.deletingLastPathComponent().appendingPathComponent("Recovery", isDirectory: true)
  }
  func setLock(_ value: Bool) {
    do {
      try FileManager.default.createDirectory(at: safetyFolder, withIntermediateDirectories: true)
      let file = safetyFolder.appendingPathComponent("locked")
      if value {
        try Data().write(to: file, options: .atomic)
      } else if FileManager.default.fileExists(atPath: file.path) {
        try FileManager.default.removeItem(at: file)
      }
      arranging = false
      draggingItemID = nil
      layoutLocked = value
    } catch { self.error = error.localizedDescription }
  }
  func checkedBackup() throws -> Data {
    let data = try backupData()
    let copy = try JSONDecoder().decode(DockBackup.self, from: data)
    try LayoutValidation.check(copy.configuration)
    return data
  }
  func protectUpdate() throws {
    guard !safeMode else { throw CocoaError(.fileReadCorruptFile) }
    let data = try checkedBackup()
    try FileManager.default.createDirectory(at: safetyFolder, withIntermediateDirectories: true)
    try data.write(to: safetyFolder.appendingPathComponent("Before-update.json"), options: .atomic)
  }
  var launchMarker: URL { safetyFolder.appendingPathComponent("Launching") }
  var workingFile: URL { safetyFolder.appendingPathComponent("Last-working.json") }
  func beginLaunch(manual: Bool, rollback: Bool) {
    if manual {
      safeMode = true
      return
    }
    guard rollback else { return }
    do {
      try FileManager.default.createDirectory(at: safetyFolder, withIntermediateDirectories: true)
      if FileManager.default.fileExists(atPath: launchMarker.path) || safeMode {
        guard !layoutLocked,
          !FileManager.default.fileExists(atPath: safetyFolder.appendingPathComponent("Retry").path)
        else {
          safeMode = true
          return
        }
        try Data().write(to: safetyFolder.appendingPathComponent("Retry"))
        try recoverWorking()
      }
      try Data().write(to: launchMarker, options: .atomic)
    } catch {
      safeMode = true
      self.error = "Safe mode. " + error.localizedDescription
    }
  }
  func recoverWorking() throws {
    guard !layoutLocked else { throw CocoaError(.fileWriteNoPermission) }
    let data = try Data(contentsOf: workingFile)
    let backup = try JSONDecoder().decode(DockBackup.self, from: data)
    try LayoutValidation.check(backup.configuration)
    do { try importBackup(data) } catch {
      safeMode = true
      throw error
    }
    error = "Recovered the last working layout. A recovery copy was saved beside the configuration."
  }
  func finishLaunch() {
    guard !safeMode, FileManager.default.fileExists(atPath: launchMarker.path) else { return }
    do {
      try checkedBackup().write(to: workingFile, options: .atomic)
      try FileManager.default.removeItem(at: launchMarker)
      try? FileManager.default.removeItem(at: safetyFolder.appendingPathComponent("Retry"))
    } catch { self.error = error.localizedDescription }
  }
}
