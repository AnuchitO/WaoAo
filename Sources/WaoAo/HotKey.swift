import Cocoa
import CoreGraphics

/// Which physical keys start dictation while held.
enum TalkKey: String, CaseIterable {
    case fn      // Globe / Fn key on the MacBook
    case rightOption
    case rightCommand
    case rightControl
    case f13     // send this from the Kinesis via Clique (Basic Actions > Function)
    case f14
    case f15

    var title: String {
        switch self {
        case .fn:  return "Hold Fn / Globe"
        case .rightOption:  return "Hold Right Option (⌥)"
        case .rightCommand: return "Hold Right Command (⌘)"
        case .rightControl: return "Hold Right Control (⌃)"
        case .f13: return "Hold F13 (e.g. from Kinesis)"
        case .f14: return "Hold F14"
        case .f15: return "Hold F15"
        }
    }

    /// Virtual key code. Fn/Globe is 63 and arrives as a flagsChanged event.
    var keyCode: Int64 {
        switch self {
        case .fn:  return 63
        case .rightOption:  return 61
        case .rightCommand: return 54
        case .rightControl: return 62
        case .f13: return 105
        case .f14: return 107
        case .f15: return 113
        }
    }
}

/// Listens (read-only) for the talk keys going down and up, system-wide.
/// Needs the "Input Monitoring" permission.
final class HotKeyMonitor {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    var enabledKeys: Set<TalkKey> = [.fn, .rightOption]

    /// Diagnostics: how many raw key events the tap has seen, and the last key code.
    private(set) var eventCount = 0
    private(set) var lastKeyCode: Int64 = -1

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var heldKeys: Set<TalkKey> = []

    var isRunning: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<HotKeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
            monitor.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)   // listen-only: never swallow keys
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) else {
            return false   // permission not granted yet
        }

        self.tap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) {
        // macOS disables taps that stall; turn it back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }

        let code = event.getIntegerValueField(.keyboardEventKeycode)
        eventCount += 1
        lastKeyCode = code

        switch type {
        case .flagsChanged:
            guard let key = TalkKey.allCases.first(where: { $0.keyCode == code }),
                  enabledKeys.contains(key) else { return }
            let flag: CGEventFlags
            switch key {
            case .fn:           flag = .maskSecondaryFn
            case .rightOption:  flag = .maskAlternate
            case .rightCommand: flag = .maskCommand
            case .rightControl: flag = .maskControl
            default: return
            }
            transition(key, down: event.flags.contains(flag))

        case .keyDown:
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            if let key = functionKey(for: code), enabledKeys.contains(key) {
                transition(key, down: true)
            }

        case .keyUp:
            if let key = functionKey(for: code), enabledKeys.contains(key) {
                transition(key, down: false)
            }

        default:
            break
        }
    }

    private func functionKey(for code: Int64) -> TalkKey? {
        [TalkKey.f13, .f14, .f15].first { $0.keyCode == code }
    }

    private func transition(_ key: TalkKey, down: Bool) {
        if down {
            let wasIdle = heldKeys.isEmpty
            heldKeys.insert(key)
            if wasIdle { DispatchQueue.main.async { [weak self] in self?.onPress?() } }
        } else {
            guard heldKeys.remove(key) != nil else { return }
            if heldKeys.isEmpty { DispatchQueue.main.async { [weak self] in self?.onRelease?() } }
        }
    }
}
