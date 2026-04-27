import Foundation

// ==========================================
// NEU: PROFILES JSON STRUKTUREN
// ==========================================
struct Profiles: Codable {
    var global: GlobalConfig
    var jobs: [String: JobProfile]?
    
    init() {
        self.global = GlobalConfig()
        self.jobs = [:]
    }
}

struct GlobalConfig: Codable {
    var max_log_files: Int?
    var max_log_size: Int64?
    var keep_hourly: Int?
    var keep_daily: Int?
    var keep_weekly: Int?
    var keep_monthly: Int?
    
    // Unsere UI-relevanten Felder
    var allow_on_battery: Bool
    var allowed_ssids: [String]
    
    // Standard-Werte für neue Konfigurationen
    init() {
        self.allow_on_battery = false
        self.allowed_ssids = []
    }
    
    // Robuster Decoder, der nicht abstürzt, wenn Felder im JSON fehlen
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        max_log_files = try container.decodeIfPresent(Int.self, forKey: .max_log_files)
        max_log_size = try container.decodeIfPresent(Int64.self, forKey: .max_log_size)
        keep_hourly = try container.decodeIfPresent(Int.self, forKey: .keep_hourly)
        keep_daily = try container.decodeIfPresent(Int.self, forKey: .keep_daily)
        keep_weekly = try container.decodeIfPresent(Int.self, forKey: .keep_weekly)
        keep_monthly = try container.decodeIfPresent(Int.self, forKey: .keep_monthly)
        
        // Fallbacks, falls sie in der JSON fehlen
        allow_on_battery = try container.decodeIfPresent(Bool.self, forKey: .allow_on_battery) ?? false
        allowed_ssids = try container.decodeIfPresent([String].self, forKey: .allowed_ssids) ?? []
    }
}

// Wir definieren die Jobs nur, damit Swift sie beim Speichern nicht aus der Datei löscht!
struct JobProfile: Codable {
    var scope: String?
    var repo: String?
    var restic_key: String?
    var rclone_key: String?
    var pre_hook: String?
    var post_hook: String?
    var check_subset: Int?
    var launch_daemon: String?
    var bw_limit: String?
    var low_priority: Bool?
}
