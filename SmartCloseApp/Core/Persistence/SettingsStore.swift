import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

private struct SendableSettingsKeyPath<Value>: @unchecked Sendable {
    let rawValue: WritableKeyPath<Settings, Value>
}

final class SettingsStore: ObservableObject {
    @Published private(set) var settings: Settings

    // The event and document queues never read SwiftUI's @Published storage.
    private let snapshotLock = NSLock()
    private var snapshot: Settings = .default
    var runtimeSettings: Settings {
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        return snapshot
    }

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let settingsKey = "SmartClose.Settings"

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? Self.makeDefaults()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        if let data = self.defaults.data(forKey: settingsKey),
           let decoded = try? decoder.decode(Settings.self, from: data) {
            self.settings = SettingsStore.normalize(settings: decoded)
            Log.settings.info("Loaded settings from defaults")
        } else {
            self.settings = Settings.default
            Log.settings.info("Using default settings (no saved settings)")
        }
        snapshot = settings
    }

    func update(_ mutate: (inout Settings) -> Void) {
        var copy = settings
        mutate(&copy)
        set(copy)
    }

    func set(_ newSettings: Settings) {
        let normalized = SettingsStore.normalize(settings: newSettings)
        snapshotLock.lock()
        snapshot = normalized
        snapshotLock.unlock()
        settings = normalized
        save(normalized)
    }

    @MainActor
    func binding<T>(for keyPath: WritableKeyPath<Settings, T>) -> Binding<T> {
        let sendableKeyPath = SendableSettingsKeyPath(rawValue: keyPath)
        return Binding(
            get: { [weak self, sendableKeyPath] in
                self?.settings[keyPath: sendableKeyPath.rawValue] ?? Settings.default[keyPath: sendableKeyPath.rawValue]
            },
            set: { [weak self, sendableKeyPath] newValue in
                self?.update { $0[keyPath: sendableKeyPath.rawValue] = newValue }
            }
        )
    }

    @MainActor
    func exportToFile() {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export SmartClose Settings")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "SmartCloseSettings.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try encoder.encode(settings)
                try data.write(to: url, options: [.atomic])
            } catch {
                Log.settings.error("Failed to export settings: \(error.localizedDescription, privacy: .public)")
                let alert = NSAlert()
                alert.messageText = String(localized: "Couldn’t export settings")
                alert.informativeText = String(localized: "Check that you can write to the selected folder and try again.")
                alert.runModal()
            }
        }
    }

    @MainActor
    func importFromFile() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Import SmartClose Settings")
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                let imported = try Settings.decodeImport(data, using: decoder)
                set(imported)
            } catch {
                Log.settings.error("Failed to import settings: \(error.localizedDescription, privacy: .public)")
                let alert = NSAlert()
                alert.messageText = String(localized: "Couldn’t import settings")
                alert.informativeText = String(localized: "Choose a valid SmartClose settings file. Your settings have not changed.")
                alert.runModal()
            }
        }
    }

    private func save(_ settings: Settings) {
        do {
            let data = try encoder.encode(settings)
            defaults.set(data, forKey: settingsKey)
            Log.settings.info("Settings saved")
        } catch {
            Log.settings.error("Failed to save settings: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func normalize(settings: Settings) -> Settings {
        var normalized = settings
        if let pauseUntil = normalized.pauseUntil, pauseUntil <= Date() {
            normalized.pauseUntil = nil
        }
        if normalized.onboardingProgress.version != OnboardingProgress.currentVersion {
            normalized.onboardingProgress = .default
        }
        if normalized.firstRunCompleted {
            normalized.onboardingProgress.requestedRelaunch = false
        }
        return normalized
    }

    /// Suites created by the UI tests and by scripts/test_launch_behavior.swift.
    private static let testSuitePrefixes = ["SmartCloseUITests.", "SmartCloseLaunchTests."]

    private static func makeDefaults() -> UserDefaults {
        let environment = ProcessInfo.processInfo.environment
        guard let suiteName = environment["SMARTCLOSE_TEST_USER_DEFAULTS_SUITE"] else {
            return .standard
        }

        // Test launches use a unique suite. Never erase a domain named by the environment.
        guard testSuitePrefixes.contains(where: suiteName.hasPrefix), let defaults = UserDefaults(suiteName: suiteName) else {
            return .standard
        }
        // UI test runners can have a different preferences container. Pass the
        // fixture into the app instead of relying on cross-process suite writes.
        if let json = environment["SMARTCLOSE_TEST_SETTINGS_JSON"], let data = json.data(using: .utf8) {
            defaults.set(data, forKey: "SmartClose.Settings")
        }
        return defaults
    }
}
