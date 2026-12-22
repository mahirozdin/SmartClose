import AppKit
import XCTest

@MainActor
final class SmartCloseUITests: XCTestCase {
    func testManualLaunchAndReopenPresentSettingsWithEitherIconPreference() throws {
        for showMenuBarIcon in [false, true] {
            let app = try configuredApp(showMenuBarIcon: showMenuBarIcon)
            app.launch()
            defer { app.terminate() }

            let settings = app.windows["SmartClose Settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            let iconToggle = settings.switches["settings.showMenuBarIcon"]
            XCTAssertTrue(iconToggle.waitForExistence(timeout: 3))
            XCTAssertEqual(iconToggle.label, "Show menu bar icon")
            XCTAssertEqual((iconToggle.value as? NSNumber)?.boolValue, showMenuBarIcon)
            settings.buttons[XCUIIdentifierCloseWindow].click()
            XCTAssertFalse(settings.exists)

            try openApp(app)
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            XCTAssertEqual(app.windows.matching(identifier: "SmartClose Settings").count, 1)
        }
    }

    func testSettingsSwitchesHaveAccessibleNamesAndUpdateTheirValues() throws {
        let app = try configuredApp(showMenuBarIcon: false)
        app.launch()
        defer { app.terminate() }
        let settings = app.windows["SmartClose Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))

        func check(_ id: String, _ title: String) {
            let control = settings.switches["settings." + id]
            XCTAssertTrue(control.waitForExistence(timeout: 2))
            XCTAssertEqual(control.label, title)
        }

        check("isEnabled", "Enable SmartClose")
        check("launchAtLogin", "Launch at login")
        check("showMenuBarIcon", "Show menu bar icon")
        check("autoUpdates", "Automatically check for updates")
        settings.staticTexts["Behavior"].click()
        check("enableCmdWHandling", "Handle Cmd+W (experimental)")
        check("ignoreMinimized", "Ignore minimized windows")
        check("ignoreHidden", "Ignore hidden windows")
        let ignoreHidden = settings.switches["settings.ignoreHidden"]
        XCTAssertEqual((ignoreHidden.value as? NSNumber)?.boolValue, true)
        ignoreHidden.click()
        XCTAssertEqual((ignoreHidden.value as? NSNumber)?.boolValue, false)

        settings.staticTexts["App Rules"].click()
        settings.radioButtons["Allow List"].click()
        check("useAllowList", "Use allow list (only apply to listed apps)")
        settings.staticTexts["Behavior"].click()
        XCTAssertEqual((ignoreHidden.value as? NSNumber)?.boolValue, false)
    }

    func testDiagnosticsReachableWithHiddenMenuBarIcon() throws {
        let app = try configuredApp(showMenuBarIcon: false)
        app.launch()
        defer { app.terminate() }

        let settings = app.windows["SmartClose Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        let diagnostics = settings.buttons["settings.showDiagnostics"]
        XCTAssertTrue(diagnostics.waitForExistence(timeout: 3))
        openDiagnostics(in: settings)
        XCTAssertTrue(app.windows["SmartClose Diagnostics"].waitForExistence(timeout: 3))
        XCTAssertEqual((settings.switches["settings.showMenuBarIcon"].value as? NSNumber)?.boolValue, false)
    }

    func testDiagnosticsPreferencesUseSwitchAndSaveLoggingLevel() throws {
        let app = try configuredApp(showMenuBarIcon: false)
        app.launch()
        let settings = app.windows["SmartClose Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        openDiagnostics(in: settings)
        let diagnostics = app.windows["SmartClose Diagnostics"]
        XCTAssertTrue(diagnostics.waitForExistence(timeout: 3))
        diagnostics.buttons["diagnostics.preferences"].click()

        let enabled = diagnostics.switches["diagnostics.enabled"]
        XCTAssertTrue(enabled.waitForExistence(timeout: 3))
        XCTAssertEqual(enabled.label, "Enable diagnostics")
        let original = try XCTUnwrap(enabled.value as? NSNumber)
        enabled.click()
        XCTAssertEqual((enabled.value as? NSNumber)?.boolValue, !original.boolValue)
        enabled.click()
        XCTAssertEqual((enabled.value as? NSNumber)?.boolValue, original.boolValue)

        let logging = diagnostics.buttons["diagnostics.loggingLevel"]
        XCTAssertTrue(logging.exists)
        logging.click()
        let verbose = app.buttons["diagnostics.loggingLevel.verbose"]
        XCTAssertTrue(verbose.waitForExistence(timeout: 3))
        verbose.click()
        XCTAssertEqual(logging.value as? String, "Verbose")
        logging.click()
        let errors = app.buttons["diagnostics.loggingLevel.error"]
        XCTAssertTrue(errors.waitForExistence(timeout: 3))
        errors.click()
        XCTAssertEqual(logging.value as? String, "Errors only")
    }

    func testDiagnosticsDisclosureHeadersMatchAndExpandIndependently() throws {
        let app = makeApp(accessibility: "missing", inputMonitoring: "missing")
        app.launchArguments += localeArguments("ru")
        let preferences = try JSONSerialization.data(withJSONObject: [
            "firstRunCompleted": true, "showMenuBarIcon": false, "launchAtLogin": false
        ])
        app.launchEnvironment["SMARTCLOSE_TEST_SETTINGS_JSON"] = try XCTUnwrap(String(data: preferences, encoding: .utf8))
        app.launch()

        let settings = app.windows["Настройки SmartClose"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        openDiagnostics(in: settings)
        let window = app.windows["Диагностика SmartClose"]
        XCTAssertTrue(window.waitForExistence(timeout: 4))

        let technical = window.buttons["diagnostics.technicalDetails"]
        let configuration = window.buttons["diagnostics.preferences"]
        XCTAssertTrue(technical.exists)
        XCTAssertTrue(configuration.exists)
        XCTAssertEqual(technical.label, "Технические сведения")
        XCTAssertEqual(configuration.label, "Настройки диагностики")
        XCTAssertEqual(technical.frame.width, configuration.frame.width)
        XCTAssertEqual(technical.frame.height, configuration.frame.height)
        XCTAssertEqual(technical.frame.minX, configuration.frame.minX)

        let bundleID = window.staticTexts["Идентификатор пакета"]
        let toggle = window.switches["diagnostics.enabled"]
        XCTAssertEqual(window.frame.width, 640, accuracy: 1)
        XCTAssertGreaterThanOrEqual(window.frame.height, 750)
        XCTAssertLessThan(window.frame.height, 790)
        XCTAssertTrue(bundleID.exists)
        XCTAssertFalse(toggle.exists)
        configuration.click()
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        XCTAssertTrue(bundleID.exists)
        technical.click()
        XCTAssertFalse(bundleID.exists)
        XCTAssertTrue(toggle.exists)
        configuration.click()
        XCTAssertFalse(toggle.exists)
        technical.click()
        XCTAssertTrue(bundleID.waitForExistence(timeout: 3))
        XCTAssertFalse(toggle.exists)
    }

    func testReopenPreservesIncompleteOnboarding() throws {
        let app = try configuredApp(showMenuBarIcon: false, firstRunCompleted: false)
        app.launch()
        defer { app.terminate() }

        let onboarding = app.windows["Welcome to SmartClose"]
        XCTAssertTrue(onboarding.waitForExistence(timeout: 5))
        onboarding.buttons[XCUIIdentifierCloseWindow].click()

        try openApp(app)
        XCTAssertTrue(onboarding.waitForExistence(timeout: 5))
        XCTAssertFalse(app.windows["SmartClose Settings"].exists)
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
    }

    func testOnboardingBlocksUntilPermissionsGranted() {
        let app = launchApp(accessibility: "missing", inputMonitoring: "missing")

        XCTAssertTrue(app.staticTexts["SmartClose needs two permissions"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        XCTAssertFalse(app.staticTexts["Quick Setup"].exists)
    }

    func testOnboardingRemovesRefreshButtons() {
        let app = launchApp(accessibility: "missing", inputMonitoring: "missing")

        XCTAssertFalse(app.buttons["Refresh Status"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "Grant Access").count, 2)
    }

    func testPermissionCallToActionsReflectState() {
        let app = launchApp(accessibility: "openSettings", inputMonitoring: "openSettings")

        XCTAssertTrue(app.staticTexts["SmartClose needs two permissions"].waitForExistence(timeout: 2))
        XCTAssertEqual(app.buttons.matching(identifier: "Open Settings").count, 2)
        XCTAssertFalse(app.buttons["Grant Access"].exists)
    }

    func testGrantedPermissionsResumeQuickSetup() {
        let app = launchApp(accessibility: "granted", inputMonitoring: "granted")

        XCTAssertTrue(app.staticTexts["Quick Setup"].waitForExistence(timeout: 2))
        let enabled = app.switches["onboarding.enableSmartClose"]
        let login = app.switches["onboarding.startAtLogin"]
        XCTAssertTrue(enabled.exists)
        XCTAssertTrue(login.exists)
        XCTAssertEqual((enabled.value as? NSNumber)?.boolValue, true)
        XCTAssertEqual((login.value as? NSNumber)?.boolValue, false)
        enabled.click()
        XCTAssertEqual((enabled.value as? NSNumber)?.boolValue, false)
        enabled.click()
        XCTAssertEqual((enabled.value as? NSNumber)?.boolValue, true)

        let snapshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        snapshot.name = "Quick Setup EN"
        snapshot.lifetime = .keepAlways
        add(snapshot)

        app.buttons["Continue"].click()
        XCTAssertTrue(app.staticTexts["All set"].waitForExistence(timeout: 3))
    }

    func testRussianQuickSetupShowsBothSwitchesAndBack() {
        let app = launchApp(accessibility: "granted", inputMonitoring: "granted", language: "ru")
        XCTAssertTrue(app.staticTexts["Быстрая настройка"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.switches["onboarding.enableSmartClose"].exists)
        XCTAssertTrue(app.switches["onboarding.startAtLogin"].exists)

        let snapshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        snapshot.name = "Quick Setup RU"
        snapshot.lifetime = .keepAlways
        add(snapshot)

        app.buttons["Назад"].click()
        XCTAssertTrue(app.staticTexts["SmartClose нужны два разрешения"].waitForExistence(timeout: 3))
    }

    func testPermissionStatusReplacesButtonWithoutMoving() {
        let app = launchApp(accessibility: "missing", inputMonitoring: "missing", language: "ru")
        let axAction = "onboarding.permission.accessibility.action"
        let inputAction = "onboarding.permission.inputMonitoring.action"
        let axStatus = "onboarding.permission.accessibility.status"
        let inputStatus = "onboarding.permission.inputMonitoring.status"

        XCTAssertTrue(app.buttons[axAction].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Нет разрешения").count, 0)
        let firstButton = app.buttons[axAction].frame
        let secondButton = app.buttons[inputAction].frame
        addPermissionScreenshot("Permissions before", app: app)

        app.terminate()
        let mixed = launchApp(accessibility: "granted", inputMonitoring: "missing", language: "ru")
        let firstStatus = mixed.descendants(matching: .any)[axStatus].firstMatch
        XCTAssertTrue(firstStatus.waitForExistence(timeout: 3))
        XCTAssertFalse(mixed.buttons[axAction].exists)
        XCTAssertTrue(mixed.buttons[inputAction].exists)
        XCTAssertEqual(firstStatus.label, "Разрешено")
        XCTAssertEqual(firstStatus.frame, firstButton)
        XCTAssertEqual(mixed.buttons[inputAction].frame, secondButton)
        XCTAssertFalse(mixed.buttons["Продолжить"].isEnabled)
        addPermissionScreenshot("Permissions mixed", app: mixed)

        mixed.terminate()
        let granted = launchApp(accessibility: "granted", inputMonitoring: "granted", language: "ru")
        XCTAssertTrue(granted.staticTexts["Быстрая настройка"].waitForExistence(timeout: 3))
        granted.buttons["Назад"].click()
        let grantedFirst = granted.descendants(matching: .any)[axStatus].firstMatch
        let grantedSecond = granted.descendants(matching: .any)[inputStatus].firstMatch
        XCTAssertTrue(grantedSecond.waitForExistence(timeout: 3))
        XCTAssertEqual(grantedFirst.frame, firstButton)
        XCTAssertEqual(grantedSecond.frame, secondButton)
        XCTAssertTrue(granted.buttons["Продолжить"].isEnabled)
        addPermissionScreenshot("Permissions after", app: granted)
    }

    private func addPermissionScreenshot(_ label: String, app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = label
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testRussianAllSetScreenResumesAndFinishes() {
        let app = makeApp(accessibility: "granted", inputMonitoring: "granted")
        app.launchArguments += localeArguments("ru")
        app.launchEnvironment["SMARTCLOSE_TEST_SETTINGS_JSON"] = """
        {"firstRunCompleted":false,"launchAtLogin":false,"onboardingProgress":{"version":1,"lastStep":"allSet","hasSeenQuickSetup":true,"requestedRelaunch":false}}
        """
        app.launch()
        XCTAssertTrue(app.staticTexts["Всё готово"].waitForExistence(timeout: 4))
        let window = app.windows.firstMatch
        let finish = window.buttons["Готово"]
        XCTAssertTrue(finish.exists)
        XCTAssertTrue(finish.isEnabled)
        addPermissionScreenshot("SmartClose third step RU", app: app)
        finish.click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 3))
    }

    func testRussianLocalizationRendersOnboarding() {
        let app = launchApp(accessibility: "missing", inputMonitoring: "missing", language: "ru")

        XCTAssertTrue(app.staticTexts["SmartClose нужны два разрешения"].waitForExistence(timeout: 2))
        XCTAssertEqual(app.buttons.matching(identifier: "Предоставить доступ").count, 2)
        XCTAssertTrue(app.buttons["Продолжить"].exists)
    }

    func testMainSectionsUseSelectedLanguage() throws {
        for language in ["en", "ru"] {
            let ru = language == "ru"
            let app = makeApp(accessibility: "missing", inputMonitoring: "missing")
            app.launchArguments += localeArguments(language)
            let settings = try JSONSerialization.data(withJSONObject: [
                "firstRunCompleted": true, "showMenuBarIcon": false, "launchAtLogin": false
            ])
            app.launchEnvironment["SMARTCLOSE_TEST_SETTINGS_JSON"] = try XCTUnwrap(String(data: settings, encoding: .utf8))
            app.launch()
            defer { app.terminate() }

            let window = app.windows[ru ? "Настройки SmartClose" : "SmartClose Settings"]
            XCTAssertTrue(window.waitForExistence(timeout: 5))
            let enabled = window.switches["settings.isEnabled"]
            XCTAssertTrue(enabled.waitForExistence(timeout: 3))
            XCTAssertEqual(enabled.label, ru ? "Включить SmartClose" : "Enable SmartClose")
            XCTAssertTrue(window.staticTexts[ru ? "Необходимый доступ" : "Required Access"].exists)
            XCTAssertTrue(window.staticTexts[ru ? "Универсальный доступ" : "Accessibility"].exists)
            XCTAssertTrue(window.staticTexts[ru ? "Мониторинг ввода" : "Input Monitoring"].exists)

            window.staticTexts[ru ? "Поведение" : "Behavior"].click()
            XCTAssertTrue(window.switches["settings.enableCmdWHandling"].waitForExistence(timeout: 3))

            window.staticTexts[ru ? "Правила приложений" : "App Rules"].click()
            let wildcardHint = ru
                ? "Используйте * как подстановочный знак в идентификаторах пакетов (с учётом регистра)."
                : "Use * as a wildcard in bundle IDs (case-sensitive)."
            XCTAssertTrue(window.staticTexts[wildcardHint].waitForExistence(timeout: 3))

            window.staticTexts[ru ? "Поиск ID приложения" : "Find App ID"].click()
            XCTAssertTrue(window.buttons[ru ? "Выбрать приложение…" : "Choose App…"].waitForExistence(timeout: 3))

            window.staticTexts[ru ? "Общее" : "General"].click()
            let diagnostics = window.buttons["settings.showDiagnostics"]
            XCTAssertTrue(diagnostics.waitForExistence(timeout: 3))
            openDiagnostics(in: window)
            XCTAssertTrue(app.windows[ru ? "Диагностика SmartClose" : "SmartClose Diagnostics"].waitForExistence(timeout: 3))
        }
    }

    private func openDiagnostics(in window: XCUIElement) {
        let button = window.buttons["settings.showDiagnostics"]
        // Permission buttons and the menu bar icon picker can move this row
        // below the visible part of the scroll view, even when it exists.
        if !window.frame.contains(button.frame.insetBy(dx: -2, dy: -6)) {
            window.scrollViews.element(boundBy: 1).scroll(byDeltaX: 0, deltaY: -580)
        }
        XCTAssertTrue(button.isHittable)
        button.click()
    }

    private func configuredApp(showMenuBarIcon: Bool, firstRunCompleted: Bool = true) throws -> XCUIApplication {
        let app = makeApp(accessibility: "missing", inputMonitoring: "missing")
        app.launchArguments += localeArguments("en")
        let data = try JSONSerialization.data(withJSONObject: [
            "firstRunCompleted": firstRunCompleted,
            "showMenuBarIcon": showMenuBarIcon,
            "launchAtLogin": false
        ])
        app.launchEnvironment["SMARTCLOSE_TEST_SETTINGS_JSON"] = try XCTUnwrap(String(data: data, encoding: .utf8))
        return app
    }

    private func openApp(_ app: XCUIApplication) throws {
        let appURL = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("SmartClose.app")
        XCTAssertTrue(FileManager.default.fileExists(atPath: appURL.path))
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.allowsRunningApplicationSubstitution = false

        let opened = expectation(description: "Launch Services opened SmartClose")
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { runningApp, error in
            XCTAssertNil(error)
            XCTAssertNotNil(runningApp)
            opened.fulfill()
        }
        wait(for: [opened], timeout: 10)
    }

    private func launchApp(accessibility: String, inputMonitoring: String, language: String? = nil) -> XCUIApplication {
        let app = makeApp(accessibility: accessibility, inputMonitoring: inputMonitoring)
        app.launchArguments += localeArguments(language ?? "en")
        app.launch()
        return app
    }

    private func localeArguments(_ language: String) -> [String] {
        ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "ru" ? "ru_RU" : "en_US"]
    }

    private func makeApp(accessibility: String, inputMonitoring: String) -> XCUIApplication {
        let app = XCUIApplication()
        let suiteName = "SmartCloseUITests.\(UUID().uuidString)"
        app.launchEnvironment["SMARTCLOSE_TEST_USER_DEFAULTS_SUITE"] = suiteName
        addTeardownBlock { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        app.launchEnvironment["SMARTCLOSE_TEST_ACCESSIBILITY"] = accessibility
        app.launchEnvironment["SMARTCLOSE_TEST_INPUT_MONITORING"] = inputMonitoring
        app.launchArguments = ["-SUEnableAutomaticChecks", "NO", "-SUHasLaunchedBefore", "YES"]
        return app
    }
}
