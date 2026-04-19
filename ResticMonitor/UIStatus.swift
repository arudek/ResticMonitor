import Foundation

// Das Codable-Protokoll erlaubt das automatische Lesen aus JSON
struct UIStatus: Codable, Identifiable {
    // SwiftUI braucht für Listen eine eindeutige ID. Wir kombinieren Job + Scope.
    var id: String { job_name + "_" + scope_name }
    
    let job_name: String
    let scope_name: String
    let launch_daemon_name: String
    let state: String // "running", "success", "error", "paused"
    let progress: Double
    let time_remaining: String
    let message: String
    let log_path: String
    let last_update: String
    let last_success: String?
}
