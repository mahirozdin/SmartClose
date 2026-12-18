import Foundation
import ServiceManagement

final class LoginItemManager {
    func setEnabled(_ enabled: Bool) {
        // Isolated UI tests must not register or unregister a real login item.
        guard ProcessInfo.processInfo.environment["SMARTCLOSE_TEST_USER_DEFAULTS_SUITE"] == nil else { return }
        do {
            let status = SMAppService.mainApp.status
            if enabled && status == .enabled { return }
            if !enabled && (status == .notRegistered || status == .notFound) { return }
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Log.settings.error("Failed to update login item: \(error.localizedDescription, privacy: .public)")
        }
    }
}
