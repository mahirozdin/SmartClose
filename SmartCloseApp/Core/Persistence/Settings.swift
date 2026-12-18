import Foundation

enum GlobalMode: String, Codable, CaseIterable, Identifiable {
    case smartClose
    case alwaysNormalClose

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .smartClose: return String(localized: "Smart close (quit on last window)")
        case .alwaysNormalClose: return String(localized: "Always normal close")
        }
    }
}

enum AppPolicy: String, Codable, CaseIterable, Identifiable {
    case `default`
    case alwaysNormalClose
    case alwaysQuitOnLastWindow
    /// Quit when the app reports no open documents after a close (issues #29, #30). For apps such
    /// as Adobe Illustrator and InDesign that keep an empty application frame open as a standard
    /// window. Asks the app over Apple Events, so macOS requests Automation permission once.
    case quitWhenLastDocumentCloses
    case disabled

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .default: return String(localized: "Default")
        case .alwaysNormalClose: return String(localized: "Always normal close")
        case .alwaysQuitOnLastWindow: return String(localized: "Always quit on last window")
        case .quitWhenLastDocumentCloses: return String(localized: "Quit when last document closes")
        case .disabled: return String(localized: "Disabled for this app")
        }
    }
}

enum DebugLoggingLevel: String, Codable, CaseIterable, Identifiable {
    case none
    case error
    case info
    case verbose

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return String(localized: "None")
        case .error: return String(localized: "Errors only")
        case .info: return String(localized: "Info")
        case .verbose: return String(localized: "Verbose")
        }
    }
}

struct OnboardingProgress: Codable, Equatable {
    enum Step: String, Codable {
        case permissions
        case quickSetup
        case allSet
    }

    static let currentVersion = 1

    var version: Int
    var lastStep: Step
    var hasSeenQuickSetup: Bool
    var requestedRelaunch: Bool

    static let `default` = OnboardingProgress(
        version: currentVersion,
        lastStep: .permissions,
        hasSeenQuickSetup: false,
        requestedRelaunch: false
    )

    static func resolvedStep(for settings: Settings, permissionsGranted: Bool) -> Step {
        guard !settings.firstRunCompleted else {
            return .allSet
        }
        guard permissionsGranted else {
            return .permissions
        }
        return settings.onboardingProgress.lastStep == .allSet ? .allSet : .quickSetup
    }
}

struct MenuBarCustomIcon: Codable, Equatable, Identifiable, Sendable {
    static let limit = 6
    static let maxPNGBytes = 32_768
    let id: UUID
    let name: String
    let png: Data
}

struct MenuBarIconSettings: Codable, Equatable, Sendable {
    static let original = "original"
    static let crossWithDot = "crossWithDot"
    var selection = Self.original
    var customIcons: [MenuBarCustomIcon] = []

    var selectedCustomIcon: MenuBarCustomIcon? { customIcons.first { $0.id.uuidString == selection } }

    mutating func sanitize() {
        var ids = Set<UUID>()
        var valid: [MenuBarCustomIcon] = []
        for icon in customIcons {
            guard !icon.png.isEmpty, icon.png.count <= MenuBarCustomIcon.maxPNGBytes,
                  !icon.name.isEmpty, icon.name.count <= 80, ids.insert(icon.id).inserted else { continue }
            valid.append(icon)
            if valid.count == MenuBarCustomIcon.limit { break }
        }
        customIcons = valid
        if selection != Self.crossWithDot && selectedCustomIcon == nil { selection = Self.original }
    }

    @discardableResult
    mutating func add(_ icon: MenuBarCustomIcon) -> Bool {
        if let existing = customIcons.first(where: { $0.png == icon.png }) {
            selection = existing.id.uuidString
            return true
        }
        guard customIcons.count < MenuBarCustomIcon.limit else { return false }
        customIcons.append(icon)
        selection = icon.id.uuidString
        return true
    }

    mutating func removeSelected() {
        guard let selectedCustomIcon else { return }
        customIcons.removeAll { $0.id == selectedCustomIcon.id }
        selection = Self.original
    }
}

struct Settings: Codable, Equatable {
    var isEnabled: Bool
    var pauseUntil: Date?
    var globalMode: GlobalMode
    var ignoredBundleIDs: [String]
    var useAllowList: Bool
    var allowedBundleIDs: [String]
    var perAppRules: [String: AppPolicy]
    var countMinimizedWindows: Bool
    var countHiddenWindows: Bool
    var diagnosticsEnabled: Bool
    var launchAtLogin: Bool
    var firstRunCompleted: Bool
    var debugLoggingLevel: DebugLoggingLevel
    var showMenuBarIcon: Bool
    var menuBarIcons: MenuBarIconSettings
    var onboardingProgress: OnboardingProgress
    /// Optional, experimental: also apply smart-close behavior to the Cmd+W shortcut.
    /// Off by default — see issue #1.
    var enableCmdWHandling: Bool
    /// Seconds to wait after a Cmd+W keystroke before re-checking the window count.
    var cmdWVerifyDelay: Double
    /// Per-app Cmd+W overrides (bundle id or wildcard -> enabled). Separate from
    /// `perAppRules`, which governs the red close button.
    var cmdWPerApp: [String: Bool]

    static let defaultIgnoredBundleIDs: [String] = []

    static let `default` = Settings(
        isEnabled: false,
        pauseUntil: nil,
        globalMode: .smartClose,
        ignoredBundleIDs: Settings.defaultIgnoredBundleIDs,
        useAllowList: false,
        allowedBundleIDs: [],
        perAppRules: [:],
        countMinimizedWindows: false,
        countHiddenWindows: false,
        diagnosticsEnabled: true,
        launchAtLogin: false,
        firstRunCompleted: false,
        debugLoggingLevel: .info,
        showMenuBarIcon: true,
        menuBarIcons: MenuBarIconSettings(),
        onboardingProgress: .default,
        enableCmdWHandling: false,
        cmdWVerifyDelay: 0.25,
        cmdWPerApp: [:]
    )

    var isPaused: Bool { isPaused(at: Date()) }

    func isPaused(at date: Date) -> Bool {
        guard let pauseUntil else { return false }
        return pauseUntil > date
    }
}

extension Settings {
    private enum CodingKeys: String, CodingKey {
        case isEnabled
        case pauseUntil
        case globalMode
        case ignoredBundleIDs
        case useAllowList
        case allowedBundleIDs
        case perAppRules
        case countMinimizedWindows
        case countHiddenWindows
        case diagnosticsEnabled
        case launchAtLogin
        case firstRunCompleted
        case debugLoggingLevel
        case showMenuBarIcon
        case menuBarIcons
        case onboardingProgress
        case enableCmdWHandling
        case cmdWVerifyDelay
        case cmdWPerApp
    }

    // Imports must contain at least one recognized, non-null setting. The
    // normal decoder stays permissive for stored preferences from older builds.
    static func decodeImport(_ data: Data, using decoder: JSONDecoder) throws -> Self {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object.contains(where: { CodingKeys(rawValue: $0.key) != nil && !($0.value is NSNull) }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try decoder.decode(Self.self, from: data)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Settings.default

        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        pauseUntil = try container.decodeIfPresent(Date.self, forKey: .pauseUntil)
        globalMode = try container.decodeIfPresent(GlobalMode.self, forKey: .globalMode) ?? defaults.globalMode
        ignoredBundleIDs = try container.decodeIfPresent([String].self, forKey: .ignoredBundleIDs) ?? defaults.ignoredBundleIDs
        useAllowList = try container.decodeIfPresent(Bool.self, forKey: .useAllowList) ?? defaults.useAllowList
        allowedBundleIDs = try container.decodeIfPresent([String].self, forKey: .allowedBundleIDs) ?? defaults.allowedBundleIDs
        // Decode rules leniently: a policy this build does not know (written by a newer version)
        // drops only that rule instead of failing the whole settings file.
        if let rawRules = try container.decodeIfPresent([String: String].self, forKey: .perAppRules) {
            perAppRules = rawRules.compactMapValues { AppPolicy(rawValue: $0) }
        } else {
            perAppRules = defaults.perAppRules
        }
        countMinimizedWindows = try container.decodeIfPresent(Bool.self, forKey: .countMinimizedWindows) ?? defaults.countMinimizedWindows
        countHiddenWindows = try container.decodeIfPresent(Bool.self, forKey: .countHiddenWindows) ?? defaults.countHiddenWindows
        diagnosticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .diagnosticsEnabled) ?? defaults.diagnosticsEnabled
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin
        firstRunCompleted = try container.decodeIfPresent(Bool.self, forKey: .firstRunCompleted) ?? defaults.firstRunCompleted
        debugLoggingLevel = try container.decodeIfPresent(DebugLoggingLevel.self, forKey: .debugLoggingLevel) ?? defaults.debugLoggingLevel
        showMenuBarIcon = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? defaults.showMenuBarIcon
        menuBarIcons = (try? container.decode(MenuBarIconSettings.self, forKey: .menuBarIcons)) ?? defaults.menuBarIcons
        menuBarIcons.sanitize()
        onboardingProgress = try container.decodeIfPresent(OnboardingProgress.self, forKey: .onboardingProgress) ?? defaults.onboardingProgress
        enableCmdWHandling = try container.decodeIfPresent(Bool.self, forKey: .enableCmdWHandling) ?? defaults.enableCmdWHandling
        cmdWVerifyDelay = try container.decodeIfPresent(Double.self, forKey: .cmdWVerifyDelay) ?? defaults.cmdWVerifyDelay
        cmdWPerApp = try container.decodeIfPresent([String: Bool].self, forKey: .cmdWPerApp) ?? defaults.cmdWPerApp
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encodeIfPresent(pauseUntil, forKey: .pauseUntil)
        try container.encode(globalMode, forKey: .globalMode)
        try container.encode(ignoredBundleIDs, forKey: .ignoredBundleIDs)
        try container.encode(useAllowList, forKey: .useAllowList)
        try container.encode(allowedBundleIDs, forKey: .allowedBundleIDs)
        try container.encode(perAppRules, forKey: .perAppRules)
        try container.encode(countMinimizedWindows, forKey: .countMinimizedWindows)
        try container.encode(countHiddenWindows, forKey: .countHiddenWindows)
        try container.encode(diagnosticsEnabled, forKey: .diagnosticsEnabled)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(firstRunCompleted, forKey: .firstRunCompleted)
        try container.encode(debugLoggingLevel, forKey: .debugLoggingLevel)
        try container.encode(showMenuBarIcon, forKey: .showMenuBarIcon)
        if menuBarIcons != MenuBarIconSettings() {
            try container.encode(menuBarIcons, forKey: .menuBarIcons)
        }
        try container.encode(onboardingProgress, forKey: .onboardingProgress)
        try container.encode(enableCmdWHandling, forKey: .enableCmdWHandling)
        try container.encode(cmdWVerifyDelay, forKey: .cmdWVerifyDelay)
        try container.encode(cmdWPerApp, forKey: .cmdWPerApp)
    }
}
