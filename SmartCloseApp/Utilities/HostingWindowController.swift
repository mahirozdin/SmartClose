import AppKit
import SwiftUI

final class HostingWindowController: NSWindowController {
    init(
        title: String, rootView: AnyView,
        size: NSSize = NSSize(width: 640, height: 520),
        unifiedTitlebar: Bool = false,
        minimumContentSize: NSSize? = nil,
        frameAutosaveName: NSWindow.FrameAutosaveName? = nil
    ) {
        let hostingView = NSHostingView(rootView: rootView)
        let window = HostingWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        if unifiedTitlebar {
            window.styleMask.insert(.fullSizeContentView)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = .clear
        }
        if let minimumContentSize {
            window.contentMinSize = minimumContentSize
        }
        window.center()
        window.title = title
        window.contentView = hostingView
        window.isReleasedWhenClosed = false
        super.init(window: window)
        if let frameAutosaveName {
            window.setFrameUsingName(frameAutosaveName)
            window.setFrameAutosaveName(frameAutosaveName)
        }
    }

    convenience init(settingsTitle title: String, rootView: AnyView) {
        self.init(title: title, rootView: rootView,
                  size: NSSize(width: 913, height: 754), unifiedTitlebar: true,
                  minimumContentSize: NSSize(width: 660, height: 420),
                  frameAutosaveName: "SmartCloseSettings")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Standard editing commands for text fields.
enum EditingShortcut {
    case selectAll, cut, copy, paste

    /// Follows the typed letter on Latin layouts, where the letter may sit on another key (AZERTY,
    /// Dvorak, Turkish F). Other scripts have no such letter, so the ANSI key position decides.
    init?(characters: String, keyCode: UInt16) {
        if let scalar = characters.unicodeScalars.first, scalar.value < 0x250 {
            switch characters.lowercased() {
            case "a": self = .selectAll
            case "x": self = .cut
            case "c": self = .copy
            case "v": self = .paste
            default: return nil
            }
            return
        }
        switch keyCode {
        case 0: self = .selectAll
        case 7: self = .cut
        case 8: self = .copy
        case 9: self = .paste
        default: return nil
        }
    }
}

/// Accessory apps do not necessarily have an Edit menu to route these shortcuts.
private final class HostingWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command,
              let editor = firstResponder as? NSTextView,
              editor.isFieldEditor,
              let shortcut = EditingShortcut(characters: event.characters ?? "", keyCode: event.keyCode)
        else { return super.performKeyEquivalent(with: event) }

        switch shortcut {
        case .selectAll: editor.selectAll(nil)
        case .cut where editor.isEditable: editor.cut(nil)
        case .copy: editor.copy(nil)
        case .paste where editor.isEditable: editor.paste(nil)
        case .cut, .paste: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}
