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


/// Accessory apps do not necessarily have an Edit menu to route these shortcuts.
private final class HostingWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command,
              let editor = firstResponder as? NSTextView,
              editor.isFieldEditor else { return super.performKeyEquivalent(with: event) }

        // ANSI key codes allow these standard commands even with a non-Latin input source.
        switch event.keyCode {
        case 0: editor.selectAll(nil)
        case 7 where editor.isEditable: editor.cut(nil)
        case 8: editor.copy(nil)
        case 9 where editor.isEditable: editor.paste(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}
