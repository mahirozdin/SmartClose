import AppKit
import Combine
import QuartzCore
import SwiftUI
import UniformTypeIdentifiers

extension Font {
    static let smartCloseExplanation = Font.system(size: 12)
}

struct SettingsView: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var permissionManager: PermissionManager
    @EnvironmentObject var inputMonitoringManager: InputMonitoringManager
    @EnvironmentObject var updaterBridge: UpdaterBridge

    let onShowDiagnostics: () -> Void

    private let refreshTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    @State private var section: SettingsSection = .general
    @State private var rulesPage = RulesPage.excluded
    @State private var pauseClock = Date()
    @State private var sidebarWidth: CGFloat = 240
    @GestureState private var dragOffset: CGFloat = 0
    @State private var choosingMenuBarIcon = false
    @State private var invalidMenuBarIcon = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(section.title)
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    switch section {
                    case .general:
                        generalSwitches
                        permissionsSection
                        importExportSection
                        SettingsCard {
                            cardActionRow("Show Diagnostics", icon: "stethoscope", action: onShowDiagnostics)
                                .accessibilityIdentifier("settings.showDiagnostics")
                        }
                    case .behavior:
                        behaviorSection
                    case .rules:
                        appRulesSection
                    case .lookup:
                        AppIDLookupView()
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(.top, 4)
            .frame(minWidth: 390, maxWidth: .infinity, maxHeight: .infinity)
            .background { Color(nsColor: .controlBackgroundColor).ignoresSafeArea(edges: .top) }
            .id(section)
        }
        .frame(minWidth: 660, minHeight: 420)
        .overlay(alignment: .leading) {
            sidebarDivider.offset(x: visibleSidebarWidth - 4)
        }
        .coordinateSpace(name: "settingsSidebar")
        .fileImporter(isPresented: $choosingMenuBarIcon, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let icon = MenuBarIconImage.load(url) else {
                invalidMenuBarIcon = true
                return
            }
            settingsStore.update { $0.menuBarIcons.add(icon) }
        }
        .alert("Couldn’t add menu bar icon", isPresented: $invalidMenuBarIcon) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Choose a supported image no larger than 5 MB.").font(.smartCloseExplanation)
        }
        .onAppear { refreshPermissions() }
        .onReceive(refreshTimer) { now in
            if section == .behavior, settingsStore.settings.isPaused(at: pauseClock) {
                pauseClock = now
            }
            guard !permissionManager.isGranted || !inputMonitoringManager.isGranted else { return }
            refreshPermissions()
        }
        .onChange(of: section) { value in
            if value == .general { refreshPermissions() }
        }
    }

    private var sidebar: some View {
        List(selection: Binding<SettingsSection?>(
            get: { section },
            set: { if let value = $0 { section = value } }
        )) {
            Section {
                ForEach(SettingsSection.allCases) { item in
                    HStack(spacing: 9) {
                        Group {
                            if section == item {
                                Image(systemName: item.symbol)
                            } else {
                                Image(systemName: item.symbol).foregroundStyle(Color.accentColor)
                            }
                        }
                            .font(.system(size: sidebarIconSize))
                            .frame(width: sidebarIconSize + 4)
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(.system(size: sidebarTextSize, weight: section == item ? .semibold : .regular))
                            .lineLimit(1)
                    }
                    .tag(item)
                }
            } header: {
                Text(verbatim: "SmartClose")
            }
        }
        .listStyle(.sidebar)
        .environment(\.defaultMinListRowHeight, sidebarRowHeight)
        .scrollContentBackground(.hidden)
        .padding(.top, 12)
        .frame(width: visibleSidebarWidth)
        .frame(maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, alignment: .leading, spacing: 0) {
            SettingsSupportMenu()
                .frame(width: 30, height: 30)
                .padding(.leading, 12)
                .padding(.top, 4)
                .padding(.bottom, 10)
        }
        .background { SettingsSidebarMaterial().ignoresSafeArea(edges: .top) }
    }

    private var sidebarSize: Int { UserDefaults.standard.integer(forKey: "NSTableViewDefaultSizeMode") }
    private var sidebarTextSize: CGFloat { sidebarSize == 3 ? 15 : sidebarSize == 1 ? 12 : 14 }
    private var sidebarIconSize: CGFloat { sidebarSize == 3 ? 19 : sidebarSize == 1 ? 15 : 17 }
    private var sidebarRowHeight: CGFloat { sidebarSize == 3 ? 38 : sidebarSize == 1 ? 24 : 30 }
    private var visibleSidebarWidth: CGFloat { clampedWidth(sidebarWidth + dragOffset) }

    private func clampedWidth(_ width: CGFloat) -> CGFloat {
        min(max(width, 150), 270)
    }

    private var sidebarDivider: some View {
        Color.clear
            .frame(width: 8)
            .contentShape(Rectangle())
            .onHover { ($0 ? NSCursor.resizeLeftRight : NSCursor.arrow).set() }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("settingsSidebar"))
                    .updating($dragOffset) { value, offset, _ in offset = value.translation.width }
                    .onEnded { value in sidebarWidth = clampedWidth(sidebarWidth + value.translation.width) }
            )
            .accessibilityLabel(Text("Sidebar divider"))
            .accessibilityValue(Text(verbatim: String(Int(visibleSidebarWidth))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: sidebarWidth = clampedWidth(sidebarWidth + 10)
                case .decrement: sidebarWidth = clampedWidth(sidebarWidth - 10)
                @unknown default: break
                }
            }
    }

    private var generalSwitches: some View {
        SettingsCard {
            switchRow("Enable SmartClose", id: "isEnabled", isOn: settingsStore.binding(for: \.isEnabled))
            cardDivider
            switchRow("Launch at login", id: "launchAtLogin", isOn: settingsStore.binding(for: \.launchAtLogin))
            cardDivider
            switchRow("Show menu bar icon", id: "showMenuBarIcon", isOn: settingsStore.binding(for: \.showMenuBarIcon))
            cardDivider
            menuBarIconRow
            cardDivider
            switchRow("Automatically check for updates", id: "autoUpdates", isOn: Binding(
                get: { updaterBridge.automaticallyChecksForUpdates },
                set: { updaterBridge.automaticallyChecksForUpdates = $0 }
            ))
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
               let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                Text("Current build: \(version) (\(build))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 9)
            }
        }
    }

    private var menuBarIconRow: some View {
        let icons = settingsStore.settings.menuBarIcons
        return VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Menu bar icon").font(.body.weight(.medium))
                    Spacer(minLength: 12)
                    menuBarIconControls(icons)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Menu bar icon").font(.body.weight(.medium))
                    menuBarIconControls(icons)
                }
            }
            if icons.customIcons.count >= MenuBarCustomIcon.limit {
                Text("Remove a custom icon before adding another.")
                    .font(.smartCloseExplanation).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }

    private func menuBarIconControls(_ icons: MenuBarIconSettings) -> some View {
        HStack(spacing: 8) {
            if let image = MenuBarIconImage.make(for: icons) {
                Image(nsImage: image).accessibilityHidden(true)
                    .frame(width: 20, height: 20)
            }
            Menu {
                menuBarIconOption(Text("Original"), id: MenuBarIconSettings.original, current: icons.selection)
                menuBarIconOption(Text("Cross"), id: MenuBarIconSettings.crossWithDot, current: icons.selection)
                ForEach(icons.customIcons) { icon in
                    menuBarIconOption(Text(verbatim: icon.name), id: icon.id.uuidString, current: icons.selection)
                }
            } label: {
                menuBarIconTitle(icons).lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 136, height: 30)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityLabel("Menu bar icon")
            .accessibilityValue(menuBarIconTitle(icons))
            .accessibilityIdentifier("settings.menuBarIconChoice")
            Button { choosingMenuBarIcon = true } label: {
                menuBarIconControlLabel(Text("Add Icon…"))
            }
            .buttonStyle(.plain)
            .fixedSize()
            .disabled(icons.customIcons.count >= MenuBarCustomIcon.limit)
            .accessibilityIdentifier("settings.addMenuBarIcon")
            if icons.selectedCustomIcon != nil {
                Button {
                    settingsStore.update { $0.menuBarIcons.removeSelected() }
                } label: {
                    Image(systemName: "trash")
                }
                .help("Remove custom icon")
                .accessibilityLabel("Remove custom icon")
                .accessibilityIdentifier("settings.removeMenuBarIcon")
            }
        }
    }

    private func menuBarIconControlLabel(_ title: Text) -> some View {
        title.lineLimit(1)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 9)
            .frame(width: 136, height: 30)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }

    private func menuBarIconTitle(_ icons: MenuBarIconSettings) -> Text {
        if let custom = icons.selectedCustomIcon { return Text(verbatim: custom.name) }
        return icons.selection == MenuBarIconSettings.crossWithDot
            ? Text("Cross") : Text("Original")
    }

    private func menuBarIconOption(_ title: Text, id: String, current: String) -> some View {
        Button {
            guard id != settingsStore.settings.menuBarIcons.selection else { return }
            settingsStore.update { $0.menuBarIcons.selection = id }
        } label: {
            if current == id { Label { title } icon: { Image(systemName: "checkmark") } }
            else { title }
        }
    }

    private func switchRow(_ title: String.LocalizationValue, id: String, isOn: Binding<Bool>) -> some View {
        let label = String(localized: title)
        return HStack {
            Text(label)
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { isOn.wrappedValue.toggle() }
                .accessibilityHidden(true)
            SettingsSwitch(label: label, identifier: "settings.\(id)", isOn: isOn)
                .fixedSize()
        }
        .padding(.vertical, 7)
        .frame(minHeight: 32)
    }

    private var permissionsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionHeading("Required Access")
            SettingsCard {
                permissionRow(permissionManager.row)
                cardDivider
                permissionRow(inputMonitoringManager.row)
                cardDivider
                Text("SmartClose only becomes active once both permissions are green and the app is enabled.")
                    .font(.smartCloseExplanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
        }
    }

    private func permissionRow(_ row: PermissionRowModel) -> some View {
        let granted = row.status == .granted
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .foregroundStyle(granted ? Color.green : Color.secondary)
                    .accessibilityHidden(true)
                Text(row.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text(row.status.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(granted ? Color(nsColor: .systemGreen) : Color.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((granted ? Color.green : Color.secondary).opacity(0.12), in: Capsule())
                    .fixedSize()
            }
            Text(row.reason)
                .font(.smartCloseExplanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 20)
            Text(row.message)
                .font(.smartCloseExplanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 20)
            if let actionTitle = row.action.title {
                Button(actionTitle) { handlePrimaryAction(for: row) }
                    .controlSize(.small)
                    .padding(.leading, 20)
                    .padding(.top, 3)
            }
        }
        .padding(.vertical, 8)
    }

    private func sectionHeading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private var cardDivider: some View {
        Rectangle().fill(Color.secondary.opacity(0.15)).frame(height: 1)
            .accessibilityHidden(true)
    }

    private var behaviorSection: some View {
        let paused = settingsStore.settings.isPaused(at: pauseClock)
        return VStack(alignment: .leading, spacing: 13) {
            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeading("Global mode")
                    FullWidthSegments(
                        label: String(localized: "Global mode"),
                        options: GlobalMode.allCases,
                        titles: [String(localized: "Smart close"), String(localized: "Always normal close")],
                        selection: settingsStore.binding(for: \.globalMode)
                    )
                    .frame(maxWidth: .infinity)

                    cardDivider
                    modeExplanation
                }
                .padding(.vertical, 10)
            }

            SettingsCard {
                switchRow("Handle Cmd+W (experimental)", id: "enableCmdWHandling", isOn: settingsStore.binding(for: \.enableCmdWHandling))
                Text("Off by default. When on, SmartClose lets the app handle Cmd+W normally first, then quits it only if that closed its last normal window. Honors the ignore/allow lists and per-app rules.")
                    .font(.smartCloseExplanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 9)
                cardDivider
                switchRow("Ignore minimized windows", id: "ignoreMinimized", isOn: settingsStore.binding(for: \.countMinimizedWindows).map { !$0 })
                cardDivider
                switchRow("Ignore hidden windows", id: "ignoreHidden", isOn: settingsStore.binding(for: \.countHiddenWindows).map { !$0 })
            }

            SettingsCard {
                cardActionRow(paused ? "Resume SmartClose" : "Pause for 1 hour",
                              icon: paused ? "play.fill" : "pause.fill") {
                    pauseClock = Date()
                    settingsStore.update { settings in
                        settings.pauseUntil = settings.isPaused ? nil : Date().addingTimeInterval(3600)
                    }
                }
            }
        }
        .onAppear { pauseClock = Date() }
    }

    private var modeExplanation: some View {
        let mode = settingsStore.settings.globalMode
        return ZStack(alignment: .topLeading) {
            ForEach(GlobalMode.allCases) { option in
                Text(modeExplanationKey(option))
                    .opacity(mode == option ? 1 : 0)
                    .accessibilityHidden(mode != option)
            }
        }
        .font(.smartCloseExplanation)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func modeExplanationKey(_ mode: GlobalMode) -> LocalizedStringKey {
        switch mode {
        case .smartClose:
            "By default, SmartClose quits an app when its last normal window closes."
        case .alwaysNormalClose:
            "By default, windows close as usual without quitting the app. Per-app rules still apply."
        }
    }

    private var appRulesSection: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Use * as a wildcard in bundle IDs (case-sensitive).")
                .font(.smartCloseExplanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            FullWidthSegments(label: String(localized: "App Rules"),
                              options: RulesPage.allCases, titles: RulesPage.allCases.map(\.title),
                              selection: $rulesPage)
                .frame(maxWidth: .infinity)

            switch rulesPage {
            case .allowed:
                SettingsCard {
                    switchRow("Use allow list (only apply to listed apps)", id: "useAllowList",
                              isOn: settingsStore.binding(for: \.useAllowList))
                }
                EditableStringList(
                    placeholder: "com.example.app",
                    items: settingsStore.binding(for: \.allowedBundleIDs)
                )
            case .excluded:
                EditableStringList(
                    placeholder: "com.apple.finder",
                    items: settingsStore.binding(for: \.ignoredBundleIDs)
                )
            case .perApp:
                AppRulesEditorView(rules: settingsStore.binding(for: \.perAppRules))
            }
        }
    }

    private var importExportSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionHeading("Settings Backup")
            SettingsCard {
                cardActionRow("Export Settings", icon: "square.and.arrow.up") { settingsStore.exportToFile() }
                cardDivider
                cardActionRow("Import Settings", icon: "square.and.arrow.down") { settingsStore.importFromFile() }
            }
        }
    }

    private func cardActionRow(_ title: LocalizedStringKey, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.body.weight(.medium))
                Spacer()
                Circle()
                    .fill(Color.secondary.opacity(0.13))
                    .frame(width: 28, height: 28)
                    .overlay(alignment: .center) {
                        Image(systemName: icon)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .offset(y: -0.5)
                    }
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsActionRowStyle())
    }

    private func refreshPermissions() {
        permissionManager.refreshStatus()
        inputMonitoringManager.refreshStatus()
    }

    private func handlePrimaryAction(for row: PermissionRowModel) {
        switch row.kind {
        case .accessibility:
            switch row.action {
            case .requestSystemPrompt:
                Log.permissions.info("Settings: user tapped Grant Access (AX)")
                permissionManager.requestAccess()
            case .openSettings:
                Log.permissions.info("Settings: user tapped Open Settings (AX)")
                permissionManager.openSystemSettings()
            case .relaunchApp:
                Log.permissions.info("Settings: user tapped Relaunch SmartClose (AX)")
                AppRelauncher.relaunch()
            case .none:
                break
            }
        case .inputMonitoring:
            switch row.action {
            case .requestSystemPrompt:
                Log.permissions.info("Settings: user tapped Grant Access (Input Monitoring)")
                inputMonitoringManager.requestAccess()
            case .openSettings:
                Log.permissions.info("Settings: user tapped Open Settings (Input Monitoring)")
                inputMonitoringManager.openSystemSettings()
            case .relaunchApp:
                Log.permissions.info("Settings: user tapped Relaunch SmartClose (Input Monitoring)")
                AppRelauncher.relaunch()
            case .none:
                break
            }
        }
    }
}

private struct SettingsSupportMenu: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSHostingView<Trigger> {
        let controller = context.coordinator
        let view = NSHostingView(rootView: Trigger { [weak controller] in controller?.toggle() })
        controller.anchor = view
        return view
    }

    func updateNSView(_ view: NSHostingView<Trigger>, context: Context) {}

    static func dismantleNSView(_ view: NSHostingView<Trigger>, coordinator: Coordinator) {
        coordinator.dismiss()
    }

    struct Trigger: View {
        let action: () -> Void
        var body: some View {
            Button(action: action) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(Color.primary.opacity(0.07), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Contact the Developer"))
            .help(Text("Contact the Developer"))
        }
    }

    @MainActor final class Coordinator: NSObject, NSWindowDelegate {
        weak var anchor: NSView?
        private var panel: ContactPanel?
        private var eventMonitor: Any?
        private var deactivationObserver: NSObjectProtocol?
        private static let repository = "https://github.com/mahirozdin/SmartClose"

        func toggle() {
            if panel != nil { dismiss(); return }
            guard let anchor, let parent = anchor.window,
                  let screen = parent.screen ?? NSScreen.main else { return }

            let button = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
            let size = NSSize(width: 246, height: 111)
            let gap: CGFloat = 6
            let visible = screen.visibleFrame.insetBy(dx: 6, dy: 6)
            let below = button.minY - gap - size.height >= visible.minY
            let x = min(max(button.minX - 16, visible.minX), visible.maxX - size.width)
            let desiredY = below ? button.minY - gap - size.height : button.maxY + gap
            let y = min(max(desiredY, visible.minY), visible.maxY - size.height)
            let offset = min(max(button.midX - x, 29), size.width - 29)

            let panel = ContactPanel(contentRect: NSRect(origin: CGPoint(x: x, y: y), size: size),
                                     styleMask: [.borderless], backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = true
            panel.delegate = self
            panel.onCancel = { [weak self] in self?.dismiss() }
            panel.setAccessibilityLabel(String(localized: "Contact the Developer"))
            panel.contentView = NSHostingView(rootView: SupportPanelContent(
                tip: offset, tipOnTop: below,
                open: { [weak self] path in
                    self?.dismiss()
                    guard let url = URL(string: Self.repository + path) else { return }
                    NSWorkspace.shared.open(url)
                }
            ))
            self.panel = panel
            let targetFrame = panel.frame
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            panel.alphaValue = 0
            if !reduceMotion {
                panel.setFrame(targetFrame.offsetBy(dx: 0, dy: below ? 4 : -4), display: false)
            }
            parent.addChildWindow(panel, ordered: .above)
            panel.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = reduceMotion ? 0.12 : 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
                if !reduceMotion {
                    panel.animator().setFrame(targetFrame, display: true)
                }
            }

            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak panel] event in
                if event.window !== panel {
                    if let anchor = self?.anchor, event.window === anchor.window,
                       anchor.bounds.contains(anchor.convert(event.locationInWindow, from: nil)) {
                        self?.dismiss()
                        return nil
                    }
                    self?.dismiss()
                }
                return event
            }
            deactivationObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismiss() }
            }
        }

        func windowDidResignKey(_ notification: Notification) { dismiss() }

        func dismiss() {
            guard let panel else { return }
            self.panel = nil
            if let eventMonitor { NSEvent.removeMonitor(eventMonitor); self.eventMonitor = nil }
            if let token = deactivationObserver {
                NotificationCenter.default.removeObserver(token)
                deactivationObserver = nil
            }
            panel.delegate = nil
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
    }
}

private final class ContactPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private struct SupportPanelContent: View {
    let tip: CGFloat
    let tipOnTop: Bool
    let open: (String) -> Void

    var body: some View {
        let contour = SupportPanelShape(tip: tip, tipOnTop: tipOnTop)
        VStack(alignment: .leading, spacing: 3) {
            Text("Contact the Developer")
                .font(.headline)
                .padding(.horizontal, 6)
                .padding(.bottom, 3)
                .accessibilityAddTraits(.isHeader)
            Divider().padding(.horizontal, 6)
            row("Report a Bug", icon: "ladybug", path: "/issues/new")
            row("Project on GitHub", icon: "chevron.left.forwardslash.chevron.right", path: "")
        }
        .padding(.horizontal, 9)
        .padding(tipOnTop ? .top : .bottom, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                SupportPanelMaterial()
                Color(nsColor: .windowBackgroundColor).opacity(0.22)
            }
        }
        .clipShape(contour)
        .overlay { contour.strokeBorderFallback(Color.primary.opacity(0.16)).allowsHitTesting(false) }
    }

    private func row(_ title: LocalizedStringKey, icon: String, path: String) -> some View {
        Button { open(path) } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(title)
                Spacer(minLength: 10)
                Image(systemName: "arrow.up.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 25)
        }
        .buttonStyle(SettingsActionRowStyle())
    }
}

private struct SupportPanelMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private struct SupportPanelShape: Shape {
    let tip: CGFloat
    let tipOnTop: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let top: CGFloat = 9, radius: CGFloat = 15
        var path = Path()
        path.move(to: CGPoint(x: radius, y: top))
        path.addLine(to: CGPoint(x: tip - 11, y: top))
        path.addQuadCurve(to: CGPoint(x: tip - 6, y: 5), control: CGPoint(x: tip - 9, y: top))
        path.addLine(to: CGPoint(x: tip - 2, y: 1))
        path.addQuadCurve(to: CGPoint(x: tip + 2, y: 1), control: CGPoint(x: tip, y: -0.8))
        path.addLine(to: CGPoint(x: tip + 6, y: 5))
        path.addQuadCurve(to: CGPoint(x: tip + 11, y: top), control: CGPoint(x: tip + 9, y: top))
        path.addLine(to: CGPoint(x: w - radius, y: top))
        path.addQuadCurve(to: CGPoint(x: w, y: top + radius), control: CGPoint(x: w, y: top))
        path.addLine(to: CGPoint(x: w, y: h - radius))
        path.addQuadCurve(to: CGPoint(x: w - radius, y: h), control: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: radius, y: h))
        path.addQuadCurve(to: CGPoint(x: 0, y: h - radius), control: CGPoint(x: 0, y: h))
        path.addLine(to: CGPoint(x: 0, y: top + radius))
        path.addQuadCurve(to: CGPoint(x: radius, y: top), control: CGPoint(x: 0, y: top))
        path.closeSubpath()
        if !tipOnTop {
            path = path.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h))
        }
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }

    func strokeBorderFallback(_ color: Color) -> some View {
        stroke(color, lineWidth: 1).clipShape(self)
    }
}

// Expose the label and identifier on the switch itself, including on macOS
// versions where SwiftUI exposes a switch and its label as separate elements.
struct SettingsSwitch: NSViewRepresentable {
    let label: String
    let identifier: String
    @Binding var isOn: Bool

    func makeCoordinator() -> Coordinator { Coordinator($isOn) }

    func makeNSView(context: Context) -> NSSwitch {
        let control = NSSwitch()
        control.controlSize = .small
        control.target = context.coordinator
        control.action = #selector(Coordinator.changed(_:))
        return control
    }

    func updateNSView(_ control: NSSwitch, context: Context) {
        context.coordinator.selection = $isOn
        control.setAccessibilityIdentifier(identifier)
        control.setAccessibilityLabel(label)
        control.isEnabled = context.environment.isEnabled
        control.state = isOn ? .on : .off
    }

    @MainActor final class Coordinator: NSObject {
        var selection: Binding<Bool>
        init(_ selection: Binding<Bool>) { self.selection = selection }
        @objc func changed(_ sender: NSSwitch) { selection.wrappedValue = sender.state == .on }
    }
}

private struct FullWidthSegments: NSViewRepresentable {
    let label: String
    let titles: [String]
    private let selectedIndex: Int
    private let onSelect: (Int) -> Void

    init<Value: Equatable>(label: String, options: [Value], titles: [String], selection: Binding<Value>) {
        self.label = label
        self.titles = titles
        selectedIndex = options.firstIndex(of: selection.wrappedValue) ?? 0
        onSelect = { index in
            guard options.indices.contains(index) else { return }
            selection.wrappedValue = options[index]
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: titles, trackingMode: .selectOne, target: context.coordinator,
            action: #selector(Coordinator.didSelect(_:))
        )
        control.controlSize = .large
        if titles.count > 2 {
            control.font = .systemFont(ofSize: 12.5, weight: .medium)
        }
        for (index, title) in titles.enumerated() {
            control.setToolTip(title, forSegment: index)
        }
        control.segmentStyle = .capsule
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) { control.borderShape = .capsule }
        #endif
        control.segmentDistribution = .fillEqually
        control.selectedSegmentBezelColor = .controlAccentColor
        control.setAccessibilityLabel(label)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.onSelect = onSelect
        control.selectedSegment = selectedIndex
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        let intrinsic = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? intrinsic.width, height: intrinsic.height)
    }

    @MainActor final class Coordinator: NSObject {
        var onSelect: ((Int) -> Void)?
        @objc func didSelect(_ sender: NSSegmentedControl) { onSelect?(sender.selectedSegment) }
    }
}

private enum RulesPage: CaseIterable {
    case allowed, excluded, perApp

    var title: String {
        switch self {
        case .allowed: String(localized: "Allow List")
        case .excluded: String(localized: "Ignore List")
        case .perApp: String(localized: "Per-App Rules")
        }
    }
}

private enum SettingsSection: CaseIterable, Identifiable {
    case general, behavior, rules, lookup

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .behavior: "Behavior"
        case .rules: "App Rules"
        case .lookup: "Find App ID"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .behavior: "switch.2"
        case .rules: "list.bullet.rectangle"
        case .lookup: "magnifyingglass"
        }
    }
}

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.secondary.opacity(0.19))
                    .allowsHitTesting(false)
            }
    }
}

private struct SettingsActionRowStyle: ButtonStyle {
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.secondary.opacity(configuration.isPressed ? 0.20 : hovered ? 0.11 : 0))
            }
            .onHover { hovered = $0 }
    }
}

private struct SettingsSidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private extension Binding where Value == Bool {
    func map(_ transform: @escaping @Sendable (Value) -> Value) -> Binding<Value> {
        Binding(
            get: { transform(wrappedValue) },
            set: { wrappedValue = transform($0) }
        )
    }
}
