import XCTest
@testable import SmartClose

final class SettingsCodableTests: XCTestCase {
    private func makeCoder() -> (JSONEncoder, JSONDecoder) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (encoder, decoder)
    }

    func testMenuBarIconRoundTripAndLegacyFallback() throws {
        let (encoder, decoder) = makeCoder()
        XCTAssertEqual(try decoder.decode(Settings.self, from: Data("{}".utf8)).menuBarIcons.selection,
                       MenuBarIconSettings.original)
        var settings = Settings.default
        let custom = MenuBarCustomIcon(id: UUID(), name: "My icon", png: Data([1, 2, 3]))
        XCTAssertTrue(settings.menuBarIcons.add(custom))
        XCTAssertEqual(try decoder.decode(Settings.self, from: encoder.encode(settings)), settings)
        settings.menuBarIcons.removeSelected()
        XCTAssertEqual(settings.menuBarIcons.selection, MenuBarIconSettings.original)
        XCTAssertTrue(settings.menuBarIcons.customIcons.isEmpty)
    }

    @MainActor
    func testMenuBarIconSurvivesReloadingSettingsStore() throws {
        let suite = "SmartClose.MenuIconQA." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let custom = MenuBarCustomIcon(id: UUID(), name: "Custom", png: Data([1, 3, 7]))
        store.update { $0.menuBarIcons.selection = MenuBarIconSettings.crossWithDot }
        XCTAssertEqual(SettingsStore(defaults: defaults).settings.menuBarIcons.selection, MenuBarIconSettings.crossWithDot)
        store.update { $0.menuBarIcons.add(custom) }
        XCTAssertEqual(SettingsStore(defaults: defaults).settings.menuBarIcons.selectedCustomIcon, custom)
        store.update { $0.menuBarIcons.removeSelected() }
        XCTAssertEqual(SettingsStore(defaults: defaults).settings.menuBarIcons.selection, MenuBarIconSettings.original)
    }

    func testInvalidAndOversizedMenuIconsDoNotBreakOtherSettings() throws {
        let (_, decoder) = makeCoder()
        let malformed = Data(#"{"isEnabled":true,"menuBarIcons":{"selection":"unknown","customIcons":"bad"}}"#.utf8)
        let settings = try decoder.decode(Settings.self, from: malformed)
        XCTAssertTrue(settings.isEnabled)
        XCTAssertEqual(settings.menuBarIcons, MenuBarIconSettings())
        let giant = MenuBarCustomIcon(id: UUID(), name: "Large", png: Data(count: MenuBarCustomIcon.maxPNGBytes + 1))
        var icons = MenuBarIconSettings(selection: giant.id.uuidString, customIcons: [giant])
        icons.sanitize()
        XCTAssertTrue(icons.customIcons.isEmpty)
        XCTAssertEqual(icons.selection, MenuBarIconSettings.original)
    }

    @MainActor
    func testMenuBarIconRenderingAndImageImport() throws {
        XCTAssertTrue(try XCTUnwrap(MenuBarIconImage.make(for: MenuBarIconSettings())).isTemplate)
        let cross = try XCTUnwrap(MenuBarIconImage.make(for: MenuBarIconSettings(selection: MenuBarIconSettings.crossWithDot)))
        XCTAssertFalse(cross.isTemplate)
        XCTAssertEqual(cross.size.width, 18)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: temp) }
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a+wAAAABJRU5ErkJggg==")!.write(to: temp)
        let icon = try XCTUnwrap(MenuBarIconImage.load(temp))
        var options = MenuBarIconSettings()
        XCTAssertTrue(options.add(icon))
        XCTAssertEqual(options.selectedCustomIcon, icon)
        XCTAssertEqual(MenuBarIconImage.make(for: options)?.isTemplate, false)
        try Data([1, 2, 3]).write(to: temp)
        XCTAssertNil(MenuBarIconImage.load(temp))
    }

    func testDefaultsHaveCmdWDisabled() {
        let settings = Settings.default
        XCTAssertFalse(settings.enableCmdWHandling)
        XCTAssertEqual(settings.cmdWVerifyDelay, 0.25, accuracy: 0.0001)
        XCTAssertTrue(settings.cmdWPerApp.isEmpty)
    }

    func testRoundTripPreservesCmdWFields() throws {
        let (encoder, decoder) = makeCoder()
        var settings = Settings.default
        settings.enableCmdWHandling = true
        settings.cmdWVerifyDelay = 0.4
        settings.cmdWPerApp = ["com.example.app": false, "com.other.*": true]

        let data = try encoder.encode(settings)
        let decoded = try decoder.decode(Settings.self, from: data)

        XCTAssertEqual(decoded, settings)
        XCTAssertTrue(decoded.enableCmdWHandling)
        XCTAssertEqual(decoded.cmdWVerifyDelay, 0.4, accuracy: 0.0001)
        XCTAssertEqual(decoded.cmdWPerApp["com.example.app"], false)
    }

    func testLegacySettingsWithoutCmdWKeysDecodeToDisabledDefaults() throws {
        // A settings blob saved by an older build that predates the Cmd+W keys.
        let legacyJSON = """
        {
          "isEnabled": true,
          "globalMode": "smartClose",
          "ignoredBundleIDs": ["com.apple.finder"],
          "useAllowList": false,
          "allowedBundleIDs": [],
          "perAppRules": {},
          "countMinimizedWindows": false,
          "countHiddenWindows": false,
          "diagnosticsEnabled": true,
          "launchAtLogin": false,
          "firstRunCompleted": true,
          "debugLoggingLevel": "info",
          "showMenuBarIcon": true,
          "onboardingProgress": {
            "version": 1,
            "lastStep": "allSet",
            "hasSeenQuickSetup": true,
            "requestedRelaunch": false
          }
        }
        """
        let (_, decoder) = makeCoder()
        let decoded = try decoder.decode(Settings.self, from: Data(legacyJSON.utf8))

        XCTAssertTrue(decoded.isEnabled)            // existing key still honored
        XCTAssertFalse(decoded.enableCmdWHandling)  // new keys fall back to safe defaults
        XCTAssertEqual(decoded.cmdWVerifyDelay, 0.25, accuracy: 0.0001)
        XCTAssertTrue(decoded.cmdWPerApp.isEmpty)
    }
}

final class LocalizationTests: XCTestCase {
    func testRussianLocalizationIsBundledAndResolvesCoreInterfaceStrings() throws {
        let testBundle = Bundle(for: LocalizationTests.self)
        let hostBundleURL = testBundle.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hostBundle = try XCTUnwrap(Bundle(url: hostBundleURL))
        let russianURL = try XCTUnwrap(hostBundle.url(forResource: "ru", withExtension: "lproj"))
        let russianBundle = try XCTUnwrap(Bundle(url: russianURL))

        XCTAssertEqual(
            russianBundle.localizedString(forKey: "SmartClose Settings", value: nil, table: nil),
            "Настройки SmartClose"
        )
        XCTAssertEqual(
            russianBundle.localizedString(forKey: "Handle Cmd+W (experimental)", value: nil, table: nil),
            "Обрабатывать Cmd+W (экспериментально)"
        )
        XCTAssertEqual(
            russianBundle.localizedString(forKey: "Grant Access", value: nil, table: nil),
            "Предоставить доступ"
        )
    }
}

final class BundledResourcesTests: XCTestCase {
    func testAppContainsBothLicenseNotices() throws {
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        let app = try String(contentsOf: resources.appendingPathComponent("LICENSE"), encoding: .utf8)
        let sparkle = try String(contentsOf: resources.appendingPathComponent("Sparkle-LICENSE.txt"), encoding: .utf8)
        XCTAssertTrue(app.contains("SmartClose contributors"))
        XCTAssertTrue(app.contains("Permission is hereby granted"))
        for notice in ["Andy Matuschak", "bsdiff", "sais-lite", "Ed25519", "SUSignatureVerifier"] {
            XCTAssertTrue(sparkle.contains(notice), notice)
        }
    }

    func testAutomationPurposeIsLocalized() throws {
        let key = "NSAppleEventsUsageDescription"
        for (language, phrase) in [("en", "open"), ("ru", "документов")] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let bundle = try XCTUnwrap(Bundle(url: url))
            let purpose = bundle.localizedString(forKey: key, value: nil, table: "InfoPlist")
            XCTAssertTrue(purpose.contains(phrase), purpose)
        }
    }
}

final class FinalAuditRegressionTests: XCTestCase {
    func testRejectsUnrelatedImportsButAcceptsLegacyPreferences() throws {
        let decoder = JSONDecoder()
        for text in ["{}", "[]", #"{"unrelated":true}"#, #"{"isEnabled":null}"#, "broken"] {
            XCTAssertThrowsError(try Settings.decodeImport(Data(text.utf8), using: decoder))
        }
        let settings = try Settings.decodeImport(Data(#"{"ignoredBundleIDs":["com.example.Test"]}"#.utf8), using: decoder)
        XCTAssertEqual(settings.ignoredBundleIDs, ["com.example.Test"])
    }

    func testManualRulePatterns() {
        for input in ["com.apple.TextEdit", "com.example.*", "org.*.Test", "*", "legacy_app", "a-b"] {
            XCTAssertTrue(InstalledApp.isValidRulePattern(input), input)
        }
        for input in ["", "bad id!", "a..b", ".bad", "bad.", "/tmp/a", "bad\n"] {
            XCTAssertFalse(InstalledApp.isValidRulePattern(input), input)
        }
    }

    func testPauseExpiresAtBoundaryWithoutChangingClock() {
        let start = Date(timeIntervalSince1970: 12345)
        var settings = Settings.default
        settings.pauseUntil = start.addingTimeInterval(3600)
        XCTAssertTrue(settings.isPaused(at: start.addingTimeInterval(3599.99)))
        XCTAssertFalse(settings.isPaused(at: start.addingTimeInterval(3600)))
        XCTAssertFalse(settings.isPaused(at: start.addingTimeInterval(3601)))
    }

    func testDelayedCmdWHonorsCurrentSettings() {
        let id = "com.example.Test"
        var active = Settings.default
        active.isEnabled = true
        active.enableCmdWHandling = true
        func pending(_ change: (inout Settings) -> Void) -> Bool {
            var settings = active
            change(&settings)
            return InterceptionController.shouldContinueCmdW(bundleID: id, hostBundleID: nil,
                                                            settings: settings, resolver: AppPolicyResolver())
        }
        XCTAssertTrue(pending { _ in })
        XCTAssertFalse(pending { $0.isEnabled = false })
        XCTAssertFalse(pending { $0.enableCmdWHandling = false })
        XCTAssertFalse(pending { $0.pauseUntil = Date.distantFuture })
        XCTAssertFalse(pending { $0.ignoredBundleIDs = [id] })
        XCTAssertFalse(pending { $0.useAllowList = true })
        XCTAssertFalse(pending { $0.globalMode = .alwaysNormalClose })
        XCTAssertFalse(pending { $0.perAppRules[id] = .quitWhenLastDocumentCloses })
    }

    func testSnapshotTracksChangesAndPause() throws {
        let suite = "SmartClose.Audit." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        store.update { $0.isEnabled = true; $0.pauseUntil = Date().addingTimeInterval(20) }
        XCTAssertEqual(store.runtimeSettings, store.settings)
        XCTAssertTrue(store.runtimeSettings.isPaused)
        store.update { $0.isEnabled = false; $0.pauseUntil = nil }
        XCTAssertFalse(store.runtimeSettings.isEnabled)
        XCTAssertFalse(store.runtimeSettings.isPaused)
    }
}

final class TestLaunchEnvironmentTests: XCTestCase {
    func testKnownTestSuitesUseTheFixtureInsteadOfRealSettings() throws {
        // The second prefix is used by scripts/test_launch_behavior.swift.
        for prefix in ["SmartCloseUITests.", "SmartCloseLaunchTests."] {
            let suite = prefix + UUID().uuidString
            setenv("SMARTCLOSE_TEST_USER_DEFAULTS_SUITE", suite, 1)
            setenv("SMARTCLOSE_TEST_SETTINGS_JSON", #"{"firstRunCompleted":true,"ignoredBundleIDs":["com.example.fixture"]}"#, 1)
            defer {
                unsetenv("SMARTCLOSE_TEST_USER_DEFAULTS_SUITE")
                unsetenv("SMARTCLOSE_TEST_SETTINGS_JSON")
                UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            }
            let settings = SettingsStore().settings
            XCTAssertTrue(settings.firstRunCompleted, prefix)
            XCTAssertEqual(settings.ignoredBundleIDs, ["com.example.fixture"], prefix)
        }
    }
}

final class EditingShortcutTests: XCTestCase {
    private func shortcut(_ typed: String, _ keyCode: UInt16) -> EditingShortcut? {
        EditingShortcut(characters: typed, keyCode: keyCode)
    }

    func testLatinLayoutsFollowTheTypedLetter() {
        // QWERTY
        XCTAssertEqual(shortcut("a", 0), .selectAll)
        XCTAssertEqual(shortcut("x", 7), .cut)
        XCTAssertEqual(shortcut("c", 8), .copy)
        XCTAssertEqual(shortcut("v", 9), .paste)
        XCTAssertEqual(shortcut("A", 0), .selectAll) // Caps Lock
        // AZERTY: A and Q trade places.
        XCTAssertEqual(shortcut("a", 12), .selectAll)
        XCTAssertNil(shortcut("q", 0))
        // Dvorak: the QWERTY X key types Q, so Command-Q must never cut.
        XCTAssertNil(shortcut("q", 7))
        XCTAssertNil(shortcut("j", 8))
        XCTAssertNil(shortcut("k", 9))
        XCTAssertEqual(shortcut("x", 11), .cut)
        XCTAssertEqual(shortcut("v", 47), .paste)
        // Turkish F: the QWERTY X, C and V keys type other letters, one of them outside ASCII.
        XCTAssertNil(shortcut("u", 0))
        XCTAssertNil(shortcut("ö", 7))
        XCTAssertEqual(shortcut("v", 8), .paste)
        XCTAssertEqual(shortcut("c", 9), .copy)
    }

    func testNonLatinLayoutsFallBackToTheKeyPosition() {
        XCTAssertEqual(shortcut("ф", 0), .selectAll)
        XCTAssertEqual(shortcut("ч", 7), .cut)
        XCTAssertEqual(shortcut("с", 8), .copy) // Cyrillic letter
        XCTAssertEqual(shortcut("μ", 9), .paste)
        XCTAssertEqual(shortcut("", 9), .paste)
        XCTAssertNil(shortcut("й", 12))
    }
}
