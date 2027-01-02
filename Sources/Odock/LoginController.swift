import AppKit
import ServiceManagement

@MainActor
final class LoginController: ObservableObject {
    static let shared = LoginController()
    @Published private(set) var enabled = false
    @Published private(set) var message: String?

    private init() { refresh() }

    func refresh() {
        message = nil
        enabled = SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval
        if SMAppService.mainApp.status == .requiresApproval {
            message = "Approve Odock in System Settings → General → Login Items."
        }
    }

    func setEnabled(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            UserDefaults.standard.set(true, forKey: "loginPreferenceConfigured")
            message = nil
        } catch { refresh(); message = "Login item: \(error.localizedDescription)"; return }
        refresh()
    }

    func enableInitially() {
        if !UserDefaults.standard.bool(forKey: "loginPreferenceConfigured") { setEnabled(true) }
        else { refresh() }
    }

    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
