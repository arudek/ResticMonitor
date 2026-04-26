import SwiftUI
import CoreWLAN // Apples natives Framework für WLAN
import CoreLocation // Für den macOS Berechtigungs-Dialog

// ==========================================
// 2. DAS NEUE SETTINGS-MENÜ (Custom Layout)
// ==========================================
struct SettingsView: View {
    @ObservedObject var manager: BackupManager
    @Binding var showSettings: Bool
    @State private var newSSID: String = ""
    
    @State private var locationHelper = LocationHelper() // Der Türöffner
    
    var body: some View {
        VStack(spacing: 0) {
            // --- HEADER ---
            HStack {
                Button(action: {
                    manager.saveProfiles()
                    showSettings = false
                }) {
                    HStack(spacing: 4) { Image(systemName: "chevron.left"); Text("Zurück") }.foregroundColor(.accentColor)
                }.buttonStyle(.plain)
                Spacer()
                Text("Einstellungen").font(.headline)
                Spacer()
                Text("Zurück").opacity(0).padding(.leading, 12)
            }
            .padding(.horizontal).padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
            Divider()
            
            // --- EINSTELLUNGEN INHALT ---
            ScrollView {
                VStack(spacing: 20) {
                    // SEKTION: ENERGIE
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ENERGIE").font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary).padding(.leading, 4)
                        Toggle("Backups im Batteriebetrieb erlauben", isOn: $manager.profiles.global.allow_on_battery)
                            .toggleStyle(.switch).padding().background(Color(NSColor.controlBackgroundColor)).cornerRadius(8)
                    }
                    
                    // SEKTION: WLAN
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ERLAUBTE WLAN-NETZWERKE").font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary).padding(.leading, 4)
                        
                        VStack(spacing: 0) {
                            // 1. Liste
                            if manager.profiles.global.allowed_ssids.isEmpty {
                                Text("Keine Einschränkung. Backups werden in jedem WLAN gestartet.").font(.caption).foregroundColor(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding()
                            } else {
                                ForEach(manager.profiles.global.allowed_ssids, id: \.self) { ssid in
                                    HStack {
                                        Image(systemName: "wifi").foregroundColor(.blue)
                                        Text(ssid).font(.system(size: 13))
                                        Spacer()
                                        Button(action: { manager.profiles.global.allowed_ssids.removeAll(where: { $0 == ssid }) }) {
                                            Image(systemName: "minus.circle.fill").foregroundColor(.red)
                                        }.buttonStyle(.plain)
                                    }.padding(); Divider()
                                }
                            }
                            
                            // 2. Smart-Vorschlag (Liest nun direkt aus dem Manager!)
                            if let current = manager.currentSSID, !manager.profiles.global.allowed_ssids.contains(current) {
                                HStack {
                                    Image(systemName: "sparkles").foregroundColor(.orange)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Aktuell verbunden:").font(.system(size: 10)).foregroundColor(.secondary)
                                        Text(current).font(.system(size: 13, weight: .bold))
                                    }
                                    Spacer()
                                    Button("Hinzufügen") { manager.profiles.global.allowed_ssids.append(current) }
                                        .buttonStyle(.borderedProminent).controlSize(.small).tint(.green)
                                }.padding().background(Color.green.opacity(0.05)); Divider()
                            }
                            
                            // 3. Manuell
                            HStack {
                                TextField("Anderes WLAN hinzufügen...", text: $newSSID).textFieldStyle(.plain).font(.system(size: 13)).onSubmit { addWLAN() }
                                Button(action: addWLAN) {
                                    Image(systemName: "plus.circle.fill").foregroundColor(newSSID.trimmingCharacters(in: .whitespaces).isEmpty ? .gray : .blue)
                                }.buttonStyle(.plain).disabled(newSSID.trimmingCharacters(in: .whitespaces).isEmpty)
                            }.padding()
                        }.background(Color(NSColor.controlBackgroundColor)).cornerRadius(8)
                    }
                }.padding(16)
            }.background(Color(NSColor.windowBackgroundColor).opacity(0.5))
        }
        .onAppear {
            // Beim Öffnen der Einstellungen den Dialog antriggern, falls Rechte fehlen.
            // Danach sofort ein WLAN-Update vom Manager anfordern.
            locationHelper.onAuthorized = {
                manager.updateWifiState()
            }
            locationHelper.triggerDialog()
            manager.updateWifiState() // Erzwingt frische Daten
        }
    }
    
    private func addWLAN() {
        let trimmed = newSSID.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty && !manager.profiles.global.allowed_ssids.contains(trimmed) {
            manager.profiles.global.allowed_ssids.append(trimmed)
            newSSID = ""
        }
    }
}

// ==========================================
// HILFSKLASSE: Der Türöffner für macOS Ortungsdienste
// ==========================================
class LocationHelper: NSObject, CLLocationManagerDelegate {
    private var locationManager = CLLocationManager()
    var onAuthorized: (() -> Void)?

    override init() {
        super.init()
        locationManager.delegate = self
    }

    func triggerDialog() {
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            // Das hier erzwingt den macOS Popup-Dialog!
            locationManager.requestAlwaysAuthorization()
        } else if status == .authorizedAlways || status == .authorized {
            onAuthorized?()
        }
    }

    // Wird automatisch aufgerufen, sobald der Nutzer im Dialog auf "Erlauben" klickt
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        if status == .authorizedAlways || status == .authorized {
            onAuthorized?()
        }
    }
}
