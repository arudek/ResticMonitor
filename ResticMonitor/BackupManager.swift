import Foundation
import Combine
import CoreWLAN // NEU
import Network // NEU: Für NWPathMonitor
import AppKit

struct WifiState: Codable {
    let ssid: String
    let timestamp: String
}

class BackupManager: ObservableObject {
    // @Published sorgt dafür, dass sich die UI sofort neu zeichnet, wenn sich Jobs ändern
    @Published var jobs: [UIStatus] = []
    @Published var pauseUntil: Date? = nil // Speichert das Ende der Pause
    @Published var profiles: Profiles = Profiles()
    @Published var currentSSID: String? = nil
    
    private let profilesPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".restic/profiles.json")
    private let wifiStatePath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".restic/wifi_state.json")
    
    // Variablen für die Dateiüberwachung
    private var fileMonitorSource: DispatchSourceFileSystemObject?
    private var fileDescriptor: Int32 = -1

    private var timer: Timer?
    private var wifiTimer: Timer? // NEU: Extra Timer für WLAN
    
    private let pathMonitor = NWPathMonitor() // Der Netzwerk-Wächter
    private let monitorQueue = DispatchQueue(label: "com.restic.wifiMonitor")
    private var statusTimer: Timer?
    
    init() {
        loadProfiles()
        setupFileMonitoring() // Startet die Überwachung der profiles.json
        setupNetworkMonitoring() // Starte den Event-Sensor
        startStatusTimer()       // Starte den Status-Timer für die JSONs
        startHeartbeat()
    }
    
    deinit {
        fileMonitorSource?.cancel()
    }
    
    func loadProfiles() {
        // Wir prüfen kurz das Änderungsdatum, um unnötige UI-Refreshes zu vermeiden
        // (Optional, aber sauberer)
        if let data = try? Data(contentsOf: profilesPath),
           let decoded = try? JSONDecoder().decode(Profiles.self, from: data) {
            
            // Wir vergleichen den Inhalt grob, um kein "Blinken" in der UI zu erzeugen,
            // wenn wir selbst gerade gespeichert haben.
            DispatchQueue.main.async {
                self.profiles = decoded
            }
        }
    }
    
    func saveProfiles() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self.profiles) {
            // Wir pausieren die Überwachung kurz, damit wir nicht auf unseren eigenen Schreibvorgang reagieren
            fileMonitorSource?.suspend()
            
            try? data.write(to: profilesPath, options: .atomic)
            
            // Kurz warten und wieder aufnehmen
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.fileMonitorSource?.resume()
            }
        }
    }

    // ==========================================
    // DATEI-ÜBERWACHUNG (Live-Reload)
    // ==========================================
    func setupFileMonitoring() {
        let folderURL = profilesPath.deletingLastPathComponent()
        
        // Wir öffnen den Ordner, um Änderungen an den darin enthaltenen Dateien zu bemerken
        fileDescriptor = open(folderURL.path, O_EVTONLY)
        guard fileDescriptor != -1 else { return }
        
        // Wir erstellen eine DispatchSource, die auf Schreibereignisse (.write) reagiert
        fileMonitorSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: .write,
            queue: .main // Wichtig: Updates auf dem Main-Thread für @Published
        )
        
        fileMonitorSource?.setEventHandler { [weak self] in
            // Wenn im Ordner geschrieben wurde, laden wir die Profile neu.
            // (loadProfiles ist sicher, da es nur lädt, wenn die Datei valide ist)
            self?.loadProfiles()
        }
        
        fileMonitorSource?.setCancelHandler { [weak self] in
            if let fd = self?.fileDescriptor {
                close(fd)
            }
        }
        
        fileMonitorSource?.resume()
    }

    private func setupNetworkMonitoring() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            // Dieser Block wird von macOS SOFORT aufgerufen,
            // wenn du das WLAN wechselst oder die Verbindung verlierst!
            print("🌐 Netzwerkänderung erkannt!")
            self?.updateWifiState()
        }
        pathMonitor.start(queue: monitorQueue)
    }
    
    private func startStatusTimer() {
        // Dieser Timer kümmert sich nur um das Einlesen der Backup-Status-JSONs
        statusTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.loadStatuses()
        }
    }
    
    func loadStatuses() {
        let fileManager = FileManager.default
        let homeDir = fileManager.homeDirectoryForCurrentUser
        let resticStatusDir = homeDir.appendingPathComponent(".restic/status")
        let resticDir = homeDir.appendingPathComponent(".restic")
        
        do {
            let files = try fileManager.contentsOfDirectory(atPath: resticStatusDir.path)
            let jsonFiles = files.filter { $0.hasPrefix("status_") && $0.hasSuffix(".json") }
            
            var loadedJobs: [UIStatus] = []
            
            for file in jsonFiles {
                let fileURL = resticStatusDir.appendingPathComponent(file)
                if let data = try? Data(contentsOf: fileURL),
                   let status = try? JSONDecoder().decode(UIStatus.self, from: data) {
                    loadedJobs.append(status)
                }
            }
            
            // UI aktualisieren (sortiert nach Job-Name)
            self.jobs = loadedJobs.sorted { $0.job_name < $1.job_name }
            
        } catch {
            print("Fehler beim Lesen des .restic Ordners: \(error)")
        }
        
        // 2. NEU: Pause-Status prüfen
        let lockPath = resticDir.appendingPathComponent("pause.lock")
        if let data = try? String(contentsOf: lockPath, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           let expireDate = ISO8601DateFormatter().date(from: data) {
            if expireDate > Date() {
                self.pauseUntil = expireDate
            } else {
                // Abgelaufene Sperre direkt löschen
                try? fileManager.removeItem(at: lockPath)
                self.pauseUntil = nil
            }
        } else {
            self.pauseUntil = nil
        }
    }
    
    func runShellCommand(_ command: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", command]
        
        do {
            try process.run()
        } catch {
            print("Fehler beim Ausführen des Befehls: \(error)")
        }
    }
    
    // Ermittelt den "Gesamtzustand" für das Menüleisten-Icon
    var overallState: String {
        if jobs.isEmpty { return "idle" }
        if jobs.contains(where: { $0.state == "running" }) { return "running" }
        if jobs.contains(where: { $0.state == "paused" }) { return "paused" }
        if jobs.contains(where: { $0.state == "error" }) { return "error" }
        return "success"
    }
    
    // ==========================================
    // NEU: Der WLAN-Sensor (Swift 6 Concurrency Safe)
    // ==========================================
    func updateWifiState() {
        DispatchQueue.global(qos: .background).async {
            // 1. Die zeitaufwendige Suche im Hintergrund
            let ssid = self.getSSID()
            
            DispatchQueue.main.async {
                // 2. UI aktualisieren (MUSS auf dem Main Actor passieren)
                self.currentSSID = ssid
                
                // 3. JSON auf dem Main Actor erstellen (verhindert die Swift 6 Warnung)
                let state = WifiState(ssid: ssid ?? "", timestamp: ISO8601DateFormatter().string(from: Date()))
                if let data = try? JSONEncoder().encode(state) {
                    
                    // Pfad sichern, bevor wir den Thread wieder wechseln
                    let path = self.wifiStatePath
                    
                    // 4. Das eigentliche Schreiben auf die SSD wieder in den Hintergrund schieben
                    DispatchQueue.global(qos: .background).async {
                        try? data.write(to: path, options: .atomic)
                    }
                }
            }
        }
    }
    
    private func getSSID() -> String? {
        // 1. CoreWLAN
        if let interface = CWWiFiClient.shared().interface(), let ssid = interface.ssid(), !ssid.isEmpty {
            return ssid
        }
        
        // 2. Terminal-Fallback (identisch zu vorher, aber nun gekapselt)
        let portProcess = Process()
        let portPipe = Pipe()
        portProcess.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        portProcess.arguments = ["-listallhardwareports"]
        portProcess.standardOutput = portPipe
        try? portProcess.run()
        
        let portData = portPipe.fileHandleForReading.readDataToEndOfFile()
        guard let portOutput = String(data: portData, encoding: .utf8) else { return nil }
        
        var wifiInterface = "en0"
        let lines = portOutput.components(separatedBy: .newlines)
        for i in 0..<lines.count {
            if lines[i].contains("Hardware Port: Wi-Fi") && i + 1 < lines.count {
                wifiInterface = lines[i+1].replacingOccurrences(of: "Device: ", with: "").trimmingCharacters(in: .whitespaces)
                break
            }
        }
        
        let ssidProcess = Process()
        let ssidPipe = Pipe()
        ssidProcess.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        ssidProcess.arguments = ["-getairportnetwork", wifiInterface]
        ssidProcess.standardOutput = ssidPipe
        try? ssidProcess.run()
        
        let ssidData = ssidPipe.fileHandleForReading.readDataToEndOfFile()
        if let ssidOutput = String(data: ssidData, encoding: .utf8) {
            if let range = ssidOutput.range(of: ": ") {
                let ssid = String(ssidOutput[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !ssid.isEmpty && !ssid.contains("Error") && !ssid.contains("not associated") {
                    return ssid
                }
            }
        }
        return nil
    }
    
    private func startHeartbeat() {
        // 1. Der reguläre Heartbeat (für den normalen Betrieb)
        Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            self?.updateWifiState()
        }
        
        // 2. SOFORT-UPDATE: Wenn der Mac aufwacht oder entsperrt wird
        // Das weckt die App aus dem App-Nap und erzeugt direkt einen frischen Zeitstempel
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updateWifiState()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updateWifiState()
        }
    }
}
