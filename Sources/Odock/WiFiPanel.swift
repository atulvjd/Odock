import AppKit
import SwiftUI
import CoreWLAN
import CoreLocation

struct WiFiNetwork: Identifiable {
    let network: CWNetwork
    var id: String { network.ssid ?? network.bssid ?? "unknown" }
    var name: String { network.ssid ?? "Hidden network" }
    var secured: Bool { !network.supportsSecurity(.none) }
}

@MainActor
final class WiFiController: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var powered = false
    @Published var connected: String?
    @Published var networks: [WiFiNetwork] = []
    @Published var busy = false
    @Published var message: String?
    @Published var authorization: CLAuthorizationStatus = .notDetermined
    private let location = CLLocationManager()
    override init() {
        super.init()
        location.delegate = self
        authorization = location.authorizationStatus
        refresh()
    }
    func refresh() {
        let previous = authorization
        authorization = location.authorizationStatus
        let interface = CWWiFiClient.shared().interface()
        powered = interface?.powerOn() ?? false
        connected = interface?.ssid()
        if interface == nil { message = "No Wi-Fi interface is available." }
        if previous != authorization && authorization == .authorizedAlways && !busy { scan() }
    }
    func requestDiscovery() {
        NSApp.activate(ignoringOtherApps: true)
        location.requestWhenInUseAuthorization()
        location.startUpdatingLocation()
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            location.stopUpdatingLocation()
            authorization = location.authorizationStatus
            scan()
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            location.stopUpdatingLocation()
            message = "Location access: \(error.localizedDescription). Check Odock in Privacy & Security → Location Services."
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            authorization = location.authorizationStatus
            if authorization == .authorizedAlways { scan() }
        }
    }
    func setPower(_ value: Bool) {
        guard !busy else { return }
        busy = true
        Task {
            let failure = await Task.detached { () -> String? in
                guard let interface = CWWiFiClient.shared().interface() else { return "No Wi-Fi interface is available." }
                do { try interface.setPower(value); return nil } catch { return error.localizedDescription }
            }.value
            message = failure
            busy = false
            refresh()
            if value && failure == nil { scan() } else if !value { networks = [] }
        }
    }
    func scan() {
        guard powered, !busy else { return }
        if authorization == .notDetermined { message = "Allow network discovery to list nearby Wi-Fi networks."; return }
        if authorization == .denied || authorization == .restricted { message = "Enable Location access for Odock to discover Wi-Fi networks, or use Wi-Fi Settings."; return }
        busy = true
        message = nil
        Task {
            let result = await Task.detached { () -> Result<[CWNetwork], Error> in
                Result {
                    guard let interface = CWWiFiClient().interface() else {
                        throw NSError(domain: "Odock.WiFi", code: 1, userInfo: [NSLocalizedDescriptionKey: "No Wi-Fi interface is available."])
                    }
                    return try interface.scanForNetworks(withName: nil).sorted { $0.rssiValue > $1.rssiValue }
                }
            }.value
            switch result {
            case .success(let values):
                var seen: Set<String> = []
                networks = values.compactMap { value in
                    guard let name = value.ssid, seen.insert(name).inserted else { return nil }
                    return WiFiNetwork(network: value)
                }
                if networks.isEmpty {
                    message = values.isEmpty ? "No nearby networks found. Try Refresh or Wi-Fi Settings." : "macOS returned networks without their names. Re-enable Odock in Location Services, then quit and reopen Odock."
                }
            case .failure(let error): message = error.localizedDescription
            }
            busy = false
            refresh()
        }
    }
    func connect(_ value: WiFiNetwork, password: String?) {
        guard !busy else { return }
        busy = true
        message = "Connecting to \(value.name)…"
        Task {
            let failure = await Task.detached { () -> String? in
                guard let interface = CWWiFiClient.shared().interface() else { return "No Wi-Fi interface is available." }
                do { try interface.associate(to: value.network, password: password); return nil }
                catch { return error.localizedDescription }
            }.value
            busy = false
            refresh()
            message = failure ?? "Connected to \(value.name)."
        }
    }
}

struct WiFiPanel: View {
    @StateObject private var wifi = WiFiController()
    @ViewState private var joining: WiFiNetwork?
    @ViewState private var password = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Wi-Fi", isOn: Binding(get: { wifi.powered }, set: { wifi.setPower($0) }))
                .toggleStyle(.switch).font(.headline).disabled(wifi.busy)
            Divider()
            if let connected = wifi.connected {
                Label(connected, systemImage: "wifi").font(.callout.weight(.semibold))
            }
            if wifi.powered {
                HStack {
                    Text("Networks").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if wifi.busy { ProgressView().controlSize(.small) }
                    Button { wifi.scan() } label: { Image(systemName: "arrow.clockwise") }.disabled(wifi.busy)
                }
                if wifi.authorization == .notDetermined {
                    Button("Allow network discovery") { wifi.requestDiscovery() }
                }
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(wifi.networks) { value in
                            Button {
                                if value.name == wifi.connected { return }
                                if value.secured { password = ""; joining = value }
                                else { wifi.connect(value, password: nil) }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "wifi").foregroundStyle(value.name == wifi.connected ? .blue : .secondary)
                                    Text(value.name).lineLimit(1)
                                    Spacer()
                                    if value.name == wifi.connected { Image(systemName: "checkmark") }
                                    if value.secured { Image(systemName: "lock.fill").font(.caption) }
                                }.padding(9).contentShape(Rectangle())
                            }.buttonStyle(.plain).disabled(wifi.busy)
                        }
                    }
                }.frame(height: min(280, CGFloat(wifi.networks.count) * 40))
            }
            if let message = wifi.message { Text(message).font(.caption).foregroundStyle(.secondary) }
            if wifi.authorization != .authorizedAlways {
                Button("Location Services settings…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
                }
            }
            Divider()
            Button("Wi-Fi Settings…") { NSWorkspace.shared.open(SystemControlKind.wifi.settingsURL) }
        }.padding(16).frame(width: 310).background(.ultraThinMaterial).preferredColorScheme(.dark)
        .onAppear { wifi.refresh(); wifi.scan() }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            if !wifi.busy { wifi.refresh() }
        }
        .sheet(item: $joining) { network in
            VStack(alignment: .leading, spacing: 16) {
                Text("Join \(network.name)").font(.headline)
                SecureField("Network password", text: $password).textFieldStyle(.roundedBorder)
                Text("Enterprise networks and special authentication can be configured in Wi-Fi Settings.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Cancel") { password = ""; joining = nil }
                    Spacer()
                    Button("Join") {
                        wifi.connect(network, password: password)
                        password = ""
                        joining = nil
                    }.buttonStyle(.borderedProminent).disabled(password.isEmpty)
                }
            }.padding(24).frame(width: 330)
        }
    }
}
