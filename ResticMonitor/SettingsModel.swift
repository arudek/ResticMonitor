import Foundation

struct Settings: Codable {
    var allow_on_battery: Bool
    var allowed_ssids: [String]
    
    // Standardwerte
    init() {
        self.allow_on_battery = false
        self.allowed_ssids = []
    }
}
