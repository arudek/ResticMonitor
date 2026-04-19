import SwiftUI

@main
struct ResticMonitorApp: App {
    @StateObject private var manager = BackupManager()

    var body: some Scene {
        MenuBarExtra {
            // Wir lagern die UI in eine eigene Ansicht aus, damit es hier übersichtlich bleibt
            BackupPopupView(manager: manager)
        } label: {
            Image(systemName: iconForState(manager.overallState))
        }
        // MAGIE: Das hier macht aus dem Dropdown ein echtes, frei gestaltbares Mini-Fenster!
        .menuBarExtraStyle(.window)
    }
    
    func iconForState(_ state: String) -> String {
        switch state {
        case "running": return "arrow.triangle.2.circlepath"
        case "error": return "exclamationmark.triangle"
        case "paused": return "pause.circle"
        case "success": return "checkmark.circle"
        default: return "externaldrive"
        }
    }
}
