import AppKit
import CoreServices
import SwiftUI
import UniformTypeIdentifiers

struct AppIDLookupView: View {
    @State private var name = ""
    @State private var request: SearchRequest?
    @State private var results: [InstalledApp]?
    @State private var isSearching = false
    @State private var invalidSelection = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter an app name or choose an app from Applications.")
                .font(.smartCloseExplanation)
                .foregroundStyle(.secondary)

            SettingsCard {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("App name", text: queryBinding)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .onSubmit(search)
                    Button(trimmedName.isEmpty ? "Choose App…" : "Find") {
                        if trimmedName.isEmpty {
                            chooseApp()
                        } else {
                            search()
                        }
                    }
                    .buttonStyle(RulesAddButtonStyle())
                    .disabled(isSearching)
                }
                .padding(.vertical, 8)
            }

            if isSearching {
                ProgressView("Searching installed apps…")
                    .controlSize(.small)
            } else if let results {
                if results.isEmpty {
                    Text("No installed apps found.").font(.smartCloseExplanation)
                        .foregroundStyle(.secondary)
                } else {
                    let duplicateNames = Set(Dictionary(grouping: results, by: { $0.name.lowercased() })
                        .filter { $0.value.count > 1 }.keys)
                    SettingsCard {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(results) { app in
                                if app.id != results.first?.id { Divider() }
                                AppIDResultRow(app: app, showPath: duplicateNames.contains(app.name.lowercased()))
                            }
                        }
                    }

                    Text("You can also copy the ID and add it manually.")
                        .font(.smartCloseExplanation)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .alert("The selected app has no valid bundle ID.", isPresented: $invalidSelection) {
            Button("OK", role: .cancel) {}
        }
        .task(id: request) {
            guard let request else { return }
            let runningApps = NSWorkspace.shared.runningApplications.compactMap(\.bundleURL)
            let worker = Task.detached(priority: .userInitiated) {
                InstalledApp.search(for: request.name, runningApps: runningApps)
            }
            let found = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled, self.request == request else { return }
            results = found
            isSearching = false
        }
    }

    private var queryBinding: Binding<String> {
        Binding(get: { name }, set: { value in
            guard value != name else { return }
            name = value
            request = nil
            results = nil
            isSearching = false
        })
    }

    @MainActor
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose App…")
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        panel.treatsFilePackagesAsDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let app = InstalledApp.read(from: url) else {
            invalidSelection = true
            return
        }
        name = app.name
        request = nil
        results = [app]
        isSearching = false
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func search() {
        guard !trimmedName.isEmpty, !isSearching else { return }
        isSearching = true
        request = SearchRequest(name: trimmedName)
    }

    private struct SearchRequest: Equatable, Sendable {
        let name: String
        private let generation = UUID()
    }
}

private struct AppIDResultRow: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    let app: InstalledApp
    let showPath: Bool
    @State private var icon: NSImage?
    @State private var copied = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                details.frame(minWidth: 145, maxWidth: .infinity, alignment: .leading)
                actions.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 8) {
                details
                HStack { Spacer(minLength: 0); actions }
            }
        }
        .padding(.vertical, 9)
        .task(id: app.url) { icon = NSWorkspace.shared.icon(forFile: app.url.path) }
    }

    private var details: some View {
        HStack(spacing: 10) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: "app").foregroundStyle(.secondary)
                }
            }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name).font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(app.bundleID)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if showPath {
                    Text(app.url.path)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .help(app.url.path)
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(app.bundleID, forType: .string)
            } label: {
                Label(copied ? "ID copied" : "Copy ID", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            Menu("Add to…") {
                ForEach(LookupDestination.allCases, id: \.self) { destination in
                    let present = destination.contains(app.bundleID, in: settingsStore.settings)
                    Button {
                        destination.add(app.bundleID, to: settingsStore)
                    } label: {
                        if present {
                            Label(destination.title, systemImage: "checkmark")
                        } else {
                            Text(destination.title)
                        }
                    }
                    .disabled(present)
                }
            }
            .fixedSize()
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}

enum LookupDestination: CaseIterable {
    case excluded, allowed

    func contains(_ id: String, in settings: Settings) -> Bool {
        settings[keyPath: list].contains(id)
    }

    func add(_ id: String, to store: SettingsStore) {
        guard InstalledApp.isValidBundleID(id), !contains(id, in: store.settings) else { return }
        store.update { $0[keyPath: list].append(id) }
    }

    var title: LocalizedStringKey {
        switch self {
        case .excluded: "Ignore List"
        case .allowed: "Allow List"
        }
    }

    private var list: WritableKeyPath<Settings, [String]> {
        switch self {
        case .excluded: \.ignoredBundleIDs
        case .allowed: \.allowedBundleIDs
        }
    }
}

struct InstalledApp: Identifiable, Sendable {
    let name: String
    let bundleID: String
    let url: URL
    var id: URL { url }

    // Automatically discovered identifiers must never enter the pattern language.
    nonisolated static func isValidRulePattern(_ pattern: String) -> Bool {
        pattern.wholeMatch(of: /[A-Za-z0-9_*-]+(?:[.][A-Za-z0-9_*-]+)*/) != nil
    }

    nonisolated static func isValidBundleID(_ id: String) -> Bool {
        // Some shipping apps use underscores, for example com.apple.Image_Capture.
        id.wholeMatch(of: /[A-Za-z0-9_-]+(?:[.][A-Za-z0-9_-]+)*/) != nil
    }

    nonisolated static func read(from candidate: URL) -> Self? {
        let url = canonicalURL(candidate)
        guard url.pathExtension.caseInsensitiveCompare("app") == .orderedSame,
              let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, isValidBundleID(id) else { return nil }
        return presentation(for: bundle, id: id, url: url)
    }

    nonisolated static func resolveRuleApp(
        bundleID: String, registeredURL: URL?, indexedURLs: (String) -> [URL] = spotlightAppURLs
    ) -> Self? {
        guard isValidBundleID(bundleID) else { return nil }
        if let registeredURL, let app = read(from: registeredURL), app.bundleID == bundleID {
            return app
        }
        // The index can retain stale results or see apps on external volumes. Always
        // verify the real bundle and the exact, case-sensitive ID before displaying it.
        return indexedURLs(bundleID)
            .lazy
            .filter { !$0.pathComponents.contains(".Trash") && !$0.pathComponents.contains(".Trashes") }
            .compactMap { read(from: $0) }
            .first { $0.bundleID == bundleID }
    }

    nonisolated private static func spotlightAppURLs(bundleID: String) -> [URL] {
        // resolveRuleApp validates the allowed characters before building this query.
        let predicate = "kMDItemCFBundleIdentifier == \"\(bundleID)\""
        guard let query = MDQueryCreate(kCFAllocatorDefault, predicate as CFString, nil, nil),
              MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }

        return (0..<MDQueryGetResultCount(query)).compactMap { index in
            guard let pointer = MDQueryGetResultAtIndex(query, index) else { return nil }
            let item = Unmanaged<MDItem>.fromOpaque(pointer).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String else { return nil }
            return URL(fileURLWithPath: path)
        }
        .sorted { $0.path < $1.path }
    }

    nonisolated private static func presentation(for bundle: Bundle, id: String, url: URL) -> Self {
        let localized = bundle.localizedInfoDictionary
        let displayName = (localized?["CFBundleDisplayName"] as? String)
            ?? (localized?["CFBundleName"] as? String)
            ?? (bundle.infoDictionary?["CFBundleDisplayName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        return Self(name: displayName, bundleID: id, url: url)
    }

    nonisolated private static func canonicalURL(_ candidate: URL) -> URL {
        let alias = (try? candidate.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true
        let target = alias
            ? ((try? URL(resolvingAliasFileAt: candidate, options: [.withoutUI, .withoutMounting])) ?? candidate)
            : candidate
        return target.resolvingSymlinksInPath().standardizedFileURL
    }

    nonisolated static func search(
        for query: String, runningApps: [URL], applicationFolders: [URL]? = nil
    ) -> [Self] {
        let files = FileManager.default
        let folders = applicationFolders ?? [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            files.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices", isDirectory: true)
        ]
        var candidates: [URL: Set<String>] = [:]
        func register(_ candidate: URL) {
            let url = canonicalURL(candidate)
            guard url.pathExtension.caseInsensitiveCompare("app") == .orderedSame else { return }
            let name = candidate.pathExtension.caseInsensitiveCompare("app") == .orderedSame
                ? candidate.deletingPathExtension().lastPathComponent
                : candidate.lastPathComponent
            candidates[url, default: []].insert(name)
        }
        for url in runningApps { register(url) }

        for folder in folders {
            guard let entries = files.enumerator(at: folder, includingPropertiesForKeys: [.isAliasFileKey],
                                                  options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in entries {
                guard !Task.isCancelled else { return [] }
                let isApp = url.pathExtension.caseInsensitiveCompare("app") == .orderedSame
                if isApp { entries.skipDescendants() }
                if isApp || (try? url.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true {
                    register(url)
                }
            }
        }

        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var matches: [(app: Self, exact: Bool)] = []
        for (url, candidateNames) in candidates {
            guard !Task.isCancelled else { return [] }
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, isValidBundleID(id) else { continue }

            let fileName = url.deletingPathExtension().lastPathComponent
            let app = presentation(for: bundle, id: id, url: url)
            let names = Array(candidateNames)
                + [app.name, fileName, bundle.infoDictionary?["CFBundleName"] as? String].compactMap { $0 }
            let exact = id == query || names.contains {
                $0.compare(query, options: options, locale: .current) == .orderedSame
            }
            guard exact || names.contains(where: { $0.range(of: query, options: options, locale: .current) != nil }) else { continue }
            matches.append((app, exact))
        }

        return matches.sorted { lhs, rhs in
            if lhs.exact != rhs.exact { return lhs.exact }
            let order = lhs.app.name.localizedStandardCompare(rhs.app.name)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.app.url.path < rhs.app.url.path
        }.map(\.app)
    }
}
