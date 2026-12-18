import AppKit
import Foundation

enum EventDisposition {
    case passThrough
    case swallow
}

enum EventMonitorError: Error, Equatable {
    case tapCreationFailed

    var message: String {
        switch self {
        case .tapCreationFailed:
            return String(localized: "macOS did not allow SmartClose to create its global event tap.")
        }
    }
}

final class EventMonitor {
    typealias Handler = (CGEventType, CGEvent) -> EventDisposition

    private var session: TapSession?

    @discardableResult
    func start(handler: @escaping Handler) -> Result<Void, EventMonitorError> {
        stop()
        let next = TapSession(handler: handler)
        let result = next.start()
        if case .success = result { session = next }
        return result
    }

    func stop() {
        session?.stop()
        session = nil
    }

    deinit { stop() }
}

// Each thread retains its own callback context until its run loop exits.
// Startup and shutdown share the lock. Only the tap thread uses the mouse flag.
private final class TapSession: @unchecked Sendable {
    private let handler: EventMonitor.Handler
    private let lock = NSLock()
    private var eventTap: CFMachPort?
    private var monitorRunLoop: CFRunLoop?
    private var swallowNextMouseUp = false

    init(handler: @escaping EventMonitor.Handler) { self.handler = handler }

    func start() -> Result<Void, EventMonitorError> {
        Log.interception.info("Event monitor start requested")

        let eventMask = (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.keyDown.rawValue)

        let callback: CGEventTapCallBack = { proxy, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<TapSession>.fromOpaque(userInfo).takeUnretainedValue()
            return monitor.handleEvent(proxy: proxy, type: type, event: event)
        }

        eventTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )

        guard eventTap != nil else {
            Log.interception.error("Failed to create event tap (nil)")
            return .failure(.tapCreationFailed)
        }
        Log.interception.info("Event tap created")

        let thread = Thread { [self] in run() }
        thread.name = "SmartClose.EventMonitor"
        thread.start()
        return .success(())
    }

    private func run() {
        lock.lock()
        guard let eventTap else { lock.unlock(); return }
        let loop = CFRunLoopGetCurrent()!
        monitorRunLoop = loop
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(loop, source, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        lock.unlock()
        Log.interception.info("Event monitor run loop started")
        CFRunLoopRun()
        Log.interception.info("Event monitor run loop ended")
    }

    func stop() {
        lock.lock()
        let tap = eventTap
        let loop = monitorRunLoop
        eventTap = nil
        monitorRunLoop = nil
        lock.unlock()
        // Disabling alone leaves the port registered with WindowServer.
        if let tap { CFMachPortInvalidate(tap) }
        if let loop { CFRunLoopStop(loop) }
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Log.interception.info("Event tap disabled by timeout/user input. Re-enabling.")
            lock.lock()
            defer { lock.unlock() }
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        // Keyboard events are only ever observed (e.g. optional Cmd+W handling); we never
        // swallow a keystroke, so the app always handles it normally first.
        if type == .keyDown {
            _ = handler(.keyDown, event)
            return Unmanaged.passUnretained(event)
        }

        if type == .leftMouseUp, swallowNextMouseUp {
            swallowNextMouseUp = false
            return nil
        }

        if type == .leftMouseDown {
            if handler(.leftMouseDown, event) == .swallow {
                swallowNextMouseUp = true
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }
}
