import Foundation
import XCTest
@testable import SmartClose

final class AppIDLookupTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory { try FileManager.default.removeItem(at: directory) }
    }

    func testReadingReturnsTheExactIDFromAnAppOutsideSearchFolders() throws {
        let url = try makeApp("Mixed", id: "example.UILookup.MixedCASE")
        XCTAssertEqual(InstalledApp.read(from: url)?.bundleID, "example.UILookup.MixedCASE")
        XCTAssertTrue(InstalledApp.search(for: "Mixed", runningApps: [], applicationFolders: []).isEmpty)
    }

    func testSearchMatchesNamesWithoutChangingTheIDCase() throws {
        _ = try makeApp("Редактор", id: "example.UILookup.Editor")
        XCTAssertEqual(search("РЕДАКТОР").map(\.bundleID), ["example.UILookup.Editor"])
    }

    func testSearchMatchesExactIDButDoesNotMatchUnrelatedNamesByIDPrefix() throws {
        let exactID = "example.UILookup.Editor"
        _ = try makeApp("Editor", id: exactID)
        _ = try makeApp("Unrelated", id: exactID + ".WebApp")
        XCTAssertEqual(search(exactID).map(\.bundleID), [exactID])
        XCTAssertEqual(search("Editor").map(\.bundleID), [exactID])
    }

    func testSameNameCanIdentifyTwoDistinctApps() throws {
        let first = try makeApp("First", name: "Duplicate Name", id: "example.UILookup.First")
        let second = try makeApp("Second", name: "Duplicate Name", id: "example.UILookup.Second")
        let results = search("Duplicate Name")
        XCTAssertEqual(Set(results.map(\.id)), Set([first, second].map { $0.resolvingSymlinksInPath().standardizedFileURL }))
        XCTAssertEqual(results.count, 2)
    }

    func testSymbolicLinkNameFindsTheAppWithoutDuplicatingIt() throws {
        let url = try makeApp("Original", id: "example.UILookup.Original")
        let link = directory.appendingPathComponent("Alternative.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        XCTAssertEqual(search("Alternative").map(\.bundleID), ["example.UILookup.Original"])
        XCTAssertEqual(search("example.UILookup.Original").count, 1)
    }

    func testNoIDAndUnmatchedQueriesReturnNoResult() throws {
        let url = try makeApp("MissingID", id: nil)
        XCTAssertNil(InstalledApp.read(from: url))
        XCTAssertTrue(search("MissingID").isEmpty)
        XCTAssertTrue(search("NothingMatchesHere").isEmpty)
    }

    func testInvalidBundleIDsAreRejectedByChooserAndSearch() throws {
        let invalid = ["", "*", "com.example.*", "   ", "not an id", ".bad", "bad.", "bad..id",
                       "app\n", " com.example.app", "com.example.app "]
        for (i, id) in invalid.enumerated() {
            let name = "InvalidCandidate-\(i)-Test"
            let url = try makeApp(name, id: id)
            XCTAssertNil(InstalledApp.read(from: url), id)
            XCTAssertTrue(search(name).isEmpty, id)
        }
    }

    func testUnderscoreIDsAreFoundAndCanBeAdded() throws {
        // Shipping apps use underscores, for example com.apple.Image_Capture.
        let id = "com.example.Image_Capture"
        let url = try makeApp("Legacy Capture", id: id)
        XCTAssertEqual(InstalledApp.read(from: url)?.bundleID, id)
        XCTAssertEqual(search("Legacy Capture").map(\.bundleID), [id])
        XCTAssertEqual(InstalledApp.resolveRuleApp(bundleID: id, registeredURL: url)?.bundleID, id)

        let suite = "SmartCloseLookupTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        LookupDestination.allowed.add(id, to: store)
        XCTAssertEqual(store.settings.allowedBundleIDs, [id])
        store.update { $0.useAllowList = true }
        let resolver = AppPolicyResolver()
        XCTAssertFalse(resolver.resolve(bundleID: id, settings: store.settings).isExcluded)
        // The underscore is literal, not a wildcard.
        XCTAssertTrue(resolver.resolve(bundleID: "com.example.ImageXCapture", settings: store.settings).isExcluded)
    }

    func testAutomaticAdditionCannotChangeRulesForUnrelatedApps() throws {
        let suite = "SmartCloseLookupTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let resolver = AppPolicyResolver()
        let other = "com.example.Other"
        store.update { $0.enableCmdWHandling = true }

        for destination in LookupDestination.allCases {
            store.update { $0.useAllowList = destination == .allowed }
            let before = store.settings
            for invalid in ["*", "com.example.*", "", "bad id"] {
                destination.add(invalid, to: store)
            }
            XCTAssertEqual(store.settings, before)
            XCTAssertEqual(resolver.resolve(bundleID: other, settings: store.settings).isExcluded,
                           before.useAllowList)
            XCTAssertEqual(resolver.cmdWEnabled(bundleID: other, settings: store.settings),
                           !before.useAllowList)
        }

        store.update { $0.ignoredBundleIDs = ["com.example.*"]; $0.useAllowList = false }
        XCTAssertTrue(resolver.resolve(bundleID: other, settings: store.settings).isExcluded)
        XCTAssertFalse(resolver.resolve(bundleID: "com.Example.Other", settings: store.settings).isExcluded)
    }

    func testLookupAddsExactIDOnceAndPreservesListModeAndOtherRules() throws {
        let suite = "SmartCloseLookupTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let id = "com.example.Mixed-Case2"
        let url = try makeApp("Editor", id: id)
        let app = try XCTUnwrap(InstalledApp.read(from: url))
        let resolver = AppPolicyResolver()
        for _ in 0..<2 { LookupDestination.allowed.add(app.bundleID, to: store) }
        XCTAssertEqual(store.settings.allowedBundleIDs, [id])
        XCTAssertTrue(store.settings.ignoredBundleIDs.isEmpty)
        XCTAssertFalse(store.settings.useAllowList)
        store.update { $0.useAllowList = true }
        XCTAssertFalse(resolver.resolve(bundleID: id, settings: store.settings).isExcluded)
        XCTAssertTrue(resolver.resolve(bundleID: "com.example.Other", settings: store.settings).isExcluded)
        for _ in 0..<2 { LookupDestination.excluded.add(app.bundleID, to: store) }
        let saved = SettingsStore(defaults: defaults).settings
        XCTAssertEqual(saved.ignoredBundleIDs, [id])
        XCTAssertEqual(saved.allowedBundleIDs, [id])
        XCTAssertTrue(saved.useAllowList)
        XCTAssertTrue(resolver.resolve(bundleID: id, settings: saved).isExcluded)
    }

    func testRulePresentationFallsBackToIndexedAppButValidatesExactID() throws {
        let id = "example.UILookup.Exact"
        let wrong = try makeApp("Wrong", id: "example.UILookup.exact")
        let exact = try makeApp("External", id: id)
        let result = InstalledApp.resolveRuleApp(bundleID: id, registeredURL: wrong) { _ in
            [wrong, exact]
        }
        XCTAssertEqual(result?.name, "External")
        XCTAssertEqual(result?.bundleID, id)
        XCTAssertNil(InstalledApp.resolveRuleApp(bundleID: id, registeredURL: wrong) { _ in [wrong] })
    }

    func testRulePresentationSkipsSpotlightForRegisteredMatchesAndWildcards() throws {
        let id = "example.UILookup.Exact"
        let app = try makeApp("Registered", id: id)
        let noLookup: (String) -> [URL] = { _ in
            XCTFail("These rules must not start an index query")
            return []
        }
        XCTAssertEqual(InstalledApp.resolveRuleApp(bundleID: id, registeredURL: app, indexedURLs: noLookup)?.name, "Registered")
        XCTAssertNil(InstalledApp.resolveRuleApp(bundleID: "example.*", registeredURL: nil, indexedURLs: noLookup))
    }

    private func search(_ query: String) -> [InstalledApp] {
        InstalledApp.search(for: query, runningApps: [], applicationFolders: [directory])
    }

    private func makeApp(_ fileName: String, name: String? = nil, id: String?) throws -> URL {
        let url = directory.appendingPathComponent("\(fileName).app", isDirectory: true)
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info = ["CFBundleName": name ?? fileName, "CFBundlePackageType": "APPL"]
        info["CFBundleIdentifier"] = id
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        return url
    }
}
