import AppKit
import Combine
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let settingsStore: SettingsStore

    private let onOpenSettings: () -> Void
    private let onShowDiagnostics: () -> Void
    private let onCheckForUpdates: () -> Void
    private let onQuit: () -> Void

    private var enabledItem: NSMenuItem!
    private var statusItemLabel: NSMenuItem!
    private var pauseItem: NSMenuItem!
    private var renderedIcon: MenuBarIconSettings?

    init(
        settingsStore: SettingsStore,
        onOpenSettings: @escaping () -> Void,
        onShowDiagnostics: @escaping () -> Void,
        onCheckForUpdates: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.onOpenSettings = onOpenSettings
        self.onShowDiagnostics = onShowDiagnostics
        self.onCheckForUpdates = onCheckForUpdates
        self.onQuit = onQuit
        super.init()
        menu.delegate = self

        configureStatusItem()
        buildMenu()
        updateMenu(settings: settingsStore.settings)

        settingsStore.$settings
            .receive(on: RunLoop.main)
            .sink { [weak self] settings in
                self?.updateMenu(settings: settings)
            }
            .store(in: &cancellables)
    }

    private var cancellables: Set<AnyCancellable> = []

    private func configureStatusItem() {
        statusItem.menu = menu
    }

    private func updateStatusImage(_ choice: MenuBarIconSettings) {
        guard choice != renderedIcon, let button = statusItem.button else { return }
        renderedIcon = choice
        button.image = MenuBarIconImage.make(for: choice)
        button.title = button.image == nil ? "SC" : ""
        button.setAccessibilityLabel("SmartClose")
    }

    private func buildMenu() {
        statusItemLabel = NSMenuItem(title: String(localized: "Status: Unknown"), action: nil, keyEquivalent: "")
        let statusActions = NSMenu()
        statusItemLabel.submenu = statusActions
        showImage(statusItemLabel)
        menu.addItem(statusItemLabel)

        enabledItem = addItem(String(localized: "Enable SmartClose"), action: #selector(toggleEnabled), to: statusActions)
        pauseItem = addItem(String(localized: "Pause for 1 hour"), action: #selector(pauseForHour), to: statusActions)

        menu.addItem(.separator())
        addItem(String(localized: "menu.settings", defaultValue: "Open Settings", comment: "Settings command in the menu bar menu"), symbol: "gearshape", action: #selector(openSettings), key: ",")
        menu.addItem(.separator())
        addItem(String(localized: "Show Diagnostics"), symbol: "stethoscope", action: #selector(showDiagnostics), key: "d")
        addItem(String(localized: "Check for Updates…"), symbol: "arrow.clockwise", action: #selector(checkForUpdates))

        menu.addItem(.separator())
        addItem(String(localized: "Quit SmartClose"), symbol: "rectangle.portrait.and.arrow.right", action: #selector(quitApp), key: "q")
    }

    @discardableResult
    private func addItem(
        _ title: String, symbol: String? = nil, action: Selector, key: String = "", to destination: NSMenu? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let symbol { item.image = menuSymbol(symbol) }
        showImage(item)
        (destination ?? menu).addItem(item)
        return item
    }

    private func showImage(_ item: NSMenuItem) {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) { item.preferredImageVisibility = .visible }
        #endif
    }

    private func menuSymbol(_ name: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    private func statusDot(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { bounds in
            color.setFill()
            NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4)).fill()
            return true
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        // The pause can expire even when no other preference has changed.
        updateMenu(settings: settingsStore.settings)
    }

    private func updateMenu(settings: Settings) {
        let paused = settings.isPaused
        let statusText: String
        let color: NSColor
        if !settings.isEnabled {
            statusText = String(localized: "Disabled")
            color = .systemRed
        } else if paused {
            statusText = String(localized: "Paused")
            color = .systemOrange
        } else {
            statusText = String(localized: "Enabled")
            color = .systemGreen
        }

        let statusTitle = String.localizedStringWithFormat(String(localized: "Status: %@"), statusText)
        statusItemLabel.title = statusTitle
        statusItemLabel.image = statusDot(color)
        enabledItem.title = settings.isEnabled ? String(localized: "Disable SmartClose") : String(localized: "Enable SmartClose")
        pauseItem.title = paused ? String(localized: "Resume SmartClose") : String(localized: "Pause for 1 hour")
        enabledItem.image = statusDot(settings.isEnabled ? .systemRed : .systemGreen)
        pauseItem.image = statusDot(paused ? .systemGreen : .systemOrange)
        updateStatusImage(settings.menuBarIcons)
        statusItem.isVisible = settings.showMenuBarIcon
    }

    @objc private func toggleEnabled() {
        settingsStore.update { $0.isEnabled.toggle() }
    }

    @objc private func pauseForHour() {
        if settingsStore.settings.isPaused {
            settingsStore.update { $0.pauseUntil = nil }
        } else {
            settingsStore.update { $0.pauseUntil = Date().addingTimeInterval(60 * 60) }
        }
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    @objc private func showDiagnostics() {
        onShowDiagnostics()
    }

    @objc private func checkForUpdates() {
        onCheckForUpdates()
    }

    @objc private func quitApp() {
        onQuit()
    }
}

@MainActor
enum MenuBarIconImage {
    private static let size = NSSize(width: 18, height: 18)
    private static let maxFileBytes = 5_242_880

    static func make(for choice: MenuBarIconSettings) -> NSImage? {
        if choice.selection == MenuBarIconSettings.crossWithDot {
            return NSImage(size: size, flipped: false) { _ in
                let cross = NSBezierPath()
                cross.lineCapStyle = .round
                cross.lineWidth = 2.2
                cross.move(to: NSPoint(x: 3.7, y: 3.7))
                cross.line(to: NSPoint(x: 12, y: 12))
                cross.move(to: NSPoint(x: 3.7, y: 14.3))
                cross.line(to: NSPoint(x: 14.3, y: 3.7))
                NSColor.labelColor.setStroke()
                cross.stroke()
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: NSRect(x: 12.1, y: 12.3, width: 3.7, height: 3.7)).fill()
                return true
            }
        }
        if let custom = choice.selectedCustomIcon, let icon = renderCustom(custom.png) {
            return icon
        }
        let original = NSImage(systemSymbolName: "xmark.circle", accessibilityDescription: "SmartClose")?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 16.5, weight: .regular))
        original?.isTemplate = true
        return original
    }

    static func load(_ url: URL) -> MenuBarCustomIcon? {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, let bytes = values.fileSize, bytes > 0, bytes <= maxFileBytes,
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let input = try? handle.read(upToCount: maxFileBytes + 1), input.count <= maxFileBytes,
              let source = CGImageSourceCreateWithData(input as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 64
              ] as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer), output.length <= MenuBarCustomIcon.maxPNGBytes else { return nil }
        let name = String(url.deletingPathExtension().lastPathComponent.prefix(80))
        guard !name.isEmpty else { return nil }
        return MenuBarCustomIcon(id: UUID(), name: name, png: output as Data)
    }

    private static func renderCustom(_ png: Data) -> NSImage? {
        guard png.count <= MenuBarCustomIcon.maxPNGBytes,
              let source = CGImageSourceCreateWithData(png as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = metadata[kCGImagePropertyPixelWidth] as? Int, (1...64).contains(width),
              let height = metadata[kCGImagePropertyPixelHeight] as? Int, (1...64).contains(height),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let scale = min(size.width / CGFloat(width), size.height / CGFloat(height))
        return NSImage(cgImage: image, size: NSSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale))
    }
}
