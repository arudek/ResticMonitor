import SwiftUI


// ==========================================
// ROOT VIEW (Der Navigator)
// ==========================================
struct BackupPopupView: View {
    @ObservedObject var manager: BackupManager
    @State private var showSettings = false
    
    var body: some View {
        // ZStack ist perfekt für Seitenwechsel im selben Fenster
        ZStack {
            if showSettings {
                SettingsView(manager: manager, showSettings: $showSettings)
                    .transition(.move(edge: .trailing)) // Kommt von rechts
            } else {
                MainDashboardView(manager: manager, showSettings: $showSettings)
                    .transition(.move(edge: .leading)) // Kommt von links
            }
        }
        .frame(width: 340, height: 440)
        .animation(.easeInOut(duration: 0.25), value: showSettings)
    }
}

// ==========================================
// 1. DAS HAUPT-DASHBOARD
// ==========================================
struct MainDashboardView: View {
    @ObservedObject var manager: BackupManager
    @Binding var showSettings: Bool
    @State private var isConfirmingQuit = false
    
    var body: some View {
        VStack(spacing: 0) {
            // --- HEADER ---
            HStack {
                Label("Restic Monitor", systemImage: "shield.checkered")
                    .font(.headline)
                Spacer()
                Button(action: { showSettings = true }) {
                    Image(systemName: "gearshape.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Einstellungen")
            }
            .padding(.horizontal).padding(.vertical, 12)
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            // --- JOB LISTE ---
            ScrollView {
                VStack(spacing: 8) {
                    if manager.jobs.isEmpty {
                        Text("Suche nach Status-Dateien...")
                            .font(.caption).foregroundColor(.secondary).padding()
                    } else {
                        ForEach(manager.jobs.sorted {
                            if $0.state == "error" && $1.state != "error" { return true }
                            if $0.state != "error" && $1.state == "error" { return false }
                            return $0.job_name < $1.job_name
                        }) { job in
                            JobRowView(job: job, manager: manager)
                        }
                    }
                }
                .padding(10)
            }
            
            Divider()
            
            // --- FOOTER ---
            HStack(spacing: 12) {
                if isConfirmingQuit {
                    Text("Beenden?").font(.system(size: 11, weight: .bold)).foregroundColor(.red)
                    Spacer()
                    Button("Abbrechen") { withAnimation { isConfirmingQuit = false } }.buttonStyle(.plain).font(.system(size: 11))
                    Button("Ja") { NSApplication.shared.terminate(nil) }.buttonStyle(.plain).font(.system(size: 11, weight: .bold)).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Color.red).cornerRadius(4)
                } else {
                    Menu {
                        Button("30 Min pausieren") { setPause(minutes: 30) }
                        Button("2 Std pausieren") { setPause(minutes: 120) }
                        Button("8 Std pausieren") { setPause(minutes: 480) }
                        Divider()
                        Button("Pause aufheben") { removePause() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: manager.pauseUntil != nil ? "pause.circle.fill" : "pause.fill")
                            if let until = manager.pauseUntil {
                                Text("Bis \(formatOnlyTime(until))").fontWeight(.bold)
                            } else {
                                Text("Pause")
                            }
                        }
                    }
                    .menuStyle(.button).controlSize(.small).tint(manager.pauseUntil != nil ? .orange : .accentColor)

                    Button(action: { manager.loadStatuses() }) { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain)

                    Spacer()
                    
                    Button(action: { withAnimation { isConfirmingQuit = true } }) { Image(systemName: "power") }.buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color(NSColor.windowBackgroundColor))
        }
    }
    
    // Hilfsfunktionen (wie vorher)
    private func formatOnlyTime(_ date: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: date)
    }
    private func setPause(minutes: Int) {
        let dateString = ISO8601DateFormatter().string(from: Date().addingTimeInterval(TimeInterval(minutes * 60)))
        let lockPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".restic/pause.lock")
        try? dateString.write(to: lockPath, atomically: true, encoding: .utf8); manager.loadStatuses()
    }
    private func removePause() {
        let lockPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".restic/pause.lock")
        try? FileManager.default.removeItem(at: lockPath); manager.loadStatuses()
    }
}



// ==========================================
// JOB ROW VIEW (Einzelne Zeile)
// ==========================================

struct JobRowView: View {
    let job: UIStatus
    @ObservedObject var manager: BackupManager
    
    var body: some View {
        // Spacing von 4 auf 6 erhöht, damit die Zeilen atmen können
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.job_name.uppercased()).font(.system(size: 13, weight: .bold))
                    
                    let isOld = isBackupOld(isoString: job.last_success)
                    // NEU: Letzter Erfolg integriert
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                        Text(formatRelativeDate(isoString: job.last_success))
                    }
                    .font(.system(size: 10))
                    .foregroundColor(isOld ? .red : (job.state == "error" ? .white.opacity(0.8) : .secondary))
                }
                
                Spacer()
                
                // Status-Label (erkennt jetzt skipped)
                Text(statusLabelText(job.state))
                    .font(.system(size: 9, weight: .black))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                    .background(job.state == "error" ? .white.opacity(0.3) : .clear)
                    .cornerRadius(4)
//                VStack(alignment: .leading, spacing: 2) {
//                    Text(job.job_name.uppercased())
//                        .font(.system(size: 13, weight: .bold)) // Von 11 auf 13
//                    
//                    Text("Update: \(formatDate(job.last_update))")
//                        .font(.system(size: 11)) // Von 9 auf 11
//                        .foregroundColor(job.state == "error" ? .white.opacity(0.8) : .secondary)
//                }
//                
//                Spacer()
//                
//                Text(job.state == "running" ? "LÄUFT" : job.state.uppercased())
//                    .font(.system(size: 9, weight: .black)) // Von 8 auf 9
//                    .padding(.horizontal, 5)
//                    .padding(.vertical, 3)
//                    .background(job.state == "error" ? .white.opacity(0.3) : .clear)
//                    .cornerRadius(4)
//                
                controlButtons
            }
            
            if job.state == "running" || job.state == "waiting" {
                let safeProgress = max(0, min(100, job.progress))
                
                ProgressView(value: safeProgress, total: 100)
                    .progressViewStyle(.linear)
                    .scaleEffect(x: 1, y: 0.6, anchor: .center) // Minimal dicker als vorher
                    .tint(job.state == "error" ? .white : (safeProgress >= 100 ? .orange : .accentColor))
                
                HStack {
                    if safeProgress >= 100 {
                        Text("Abschluss/Check...").font(.system(size: 11)).italic() // Von 10 auf 11
                    } else {
                        Text(job.message).font(.system(size: 11)) // Von 10 auf 11
                        Spacer()
                        Text(job.time_remaining).font(.system(size: 11, weight: .medium))
                    }
                }
                .foregroundColor(job.state == "error" ? .white : .secondary)
            } else if job.state != "error" {
                HStack(spacing: 4) {
                    // Cleveres Icon für die Skipped-Zustände
                    if job.state == "skipped_battery" { Image(systemName: "battery.25") }
                    if job.state == "skipped_wifi" { Image(systemName: "wifi.exclamationmark") }
                    
                    Text(job.message)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(10) // Padding leicht erhöht für bessere Proportionen
        .background(backgroundColor)
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onTapGesture {
            let url = URL(fileURLWithPath: job.log_path)
            NSWorkspace.shared.open(url)
        }
    }

    // NEU: Hilfsfunktionen für die UI
    private func statusLabelText(_ state: String) -> String {
        switch state {
        case "running": return "LÄUFT"
        case "skipped_battery", "skipped_wifi": return "ÜBERSPRUNGEN"
        default: return state.uppercased()
        }
    }
    
//    private func formatLastSuccess(_ isoString: String?) -> String {
//        guard let isoString = isoString, !isoString.isEmpty else { return "Nie" }
//        let formatter = ISO8601DateFormatter()
//        guard let date = formatter.date(from: isoString) else { return "Unbekannt" }
//        
//        let displayFormatter = DateFormatter()
//        displayFormatter.dateStyle = .medium // z.B. "17.04.2026"
//        displayFormatter.timeStyle = .short  // z.B. "14:30"
//        return displayFormatter.string(from: date)
//    }
    
    func formatRelativeDate(isoString: String?) -> String {
        guard let isoString = isoString, !isoString.isEmpty else { return "Nie" }
        
        // 1. ISO-String in ein echtes Swift-Date umwandeln
        let isoFormatter = ISO8601DateFormatter()
        guard let date = isoFormatter.date(from: isoString) else { return isoString }
        
        // 2. Das absolute Datum formatieren (z.B. "26.04. 15:30")
        let absoluteFormatter = DateFormatter()
        absoluteFormatter.dateFormat = "dd.MM. HH:mm"
        let absoluteString = absoluteFormatter.string(from: date)
        
        // 3. Den relativen Text erzeugen (z.B. "vor 2 Stunden")
        let relativeFormatter = RelativeDateTimeFormatter()
        relativeFormatter.locale = Locale(identifier: "de_DE") // Auf Deutsch erzwingen
        relativeFormatter.dateTimeStyle = .named // Nutzt "gestern" statt "vor 1 Tag"
        
        let relativeString = relativeFormatter.localizedString(for: date, relativeTo: Date())
        
        // 4. Beides zusammenfügen
        return "\(absoluteString) (\(relativeString))"
    }
    
    func isBackupOld(isoString: String?) -> Bool {
        guard let isoString = isoString,
              let date = ISO8601DateFormatter().date(from: isoString) else { return true } // Wenn kein Datum da ist, ist es "alt/fehlerhaft"
        
        // Wenn das Backup älter als 24 Stunden (86400 Sekunden) ist, gibt er true zurück
        return Date().timeIntervalSince(date) > 86400
    }

    private var backgroundColor: Color {
        if job.state == "error" { return Color.red.opacity(0.9) }
        return Color(NSColor.controlBackgroundColor)
    }

    private var controlButtons: some View {
        Group {
            if job.state == "running" || job.state == "waiting" {
                Button(action: { runCmd("stop") }) {
                    Image(systemName: "stop.circle.fill")
                        .foregroundColor(job.state == "error" ? .white : .red)
                }
            } else {
                Button(action: { runCmd("kickstart -k") }) {
                    Image(systemName: "play.circle.fill")
                        .foregroundColor(job.state == "error" ? .white : .green)
                }
            }
        }.buttonStyle(.plain).font(.title3)
    }

    private func runCmd(_ action: String) {
        let cmd = "launchctl \(action) gui/\(getuid())/\(job.launch_daemon_name)"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", cmd]
        try? process.run()
    }

    private func formatDate(_ isoString: String) -> String {
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: isoString) else { return "--:--" }
        let displayFormatter = DateFormatter()
        displayFormatter.dateFormat = "HH:mm:ss"
        return displayFormatter.string(from: date)
    }
}

//#Preview {
//    BackupPopupView(manager: .constant(BackupManager()))
//}
