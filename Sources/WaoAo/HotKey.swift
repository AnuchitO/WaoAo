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
    /// Any extra keys the user recorded (virtual key codes).
    var customCodes: Set<Int64> = []
    /// When set, the next key pressed is reported here instead of starting dictation.
    var recorder: ((Int64) -> Void)?

    /// Diagnostics: how many raw key events the tap has seen, and the last key code.
    private(set) var eventCount = 0
    private(set) var lastKeyCode: Int64 = -1

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var heldKeys: Set<Int64> = []

    private var activeCodes: Set<Int64> { Set(enabledKeys.map(\.keyCode)).union(customCodes) }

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
            guard let flag = KeyNames.modifierFlag(for: code) else { return }
            let down = event.flags.contains(flag)
            if down, let recorder {
                self.recorder = nil
                DispatchQueue.main.async { recorder(code) }
                return
            }
            guard activeCodes.contains(code) else { return }
            transition(code, down: down)

        case .keyDown:
            if let recorder {
                self.recorder = nil
                DispatchQueue.main.async { recorder(code) }
                return
            }
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            if KeyNames.modifierFlag(for: code) == nil, activeCodes.contains(code) {
                transition(code, down: true)
            }

        case .keyUp:
            if KeyNames.modifierFlag(for: code) == nil, activeCodes.contains(code) {
                transition(code, down: false)
            }

        default:
            break
        }
    }

    private func transition(_ key: Int64, down: Bool) {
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


/// Names and modifier info for any key code, used for custom talk keys.
enum KeyNames {
    /// Modifier keys arrive as flagsChanged; this says which flag shows "down".
    static func modifierFlag(for code: Int64) -> CGEventFlags? {
        switch code {
        case 63: return .maskSecondaryFn
        case 54, 55: return .maskCommand
        case 56, 60: return .maskShift
        case 58, 61: return .maskAlternate
        case 59, 62: return .maskControl
        default: return nil   // Caps Lock (57) only toggles, so it can't be "held"
        }
    }

    static func name(for code: Int64) -> String {
        let names: [Int64: String] = [
            63: "Fn / Globe", 54: "Right Command ⌘", 55: "Left Command ⌘", 56: "Left Shift ⇧", 60: "Right Shift ⇧",
            58: "Left Option ⌥", 61: "Right Option ⌥", 59: "Left Control ⌃", 62: "Right Control ⌃",
            49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 53: "Esc", 117: "Forward Delete",
            123: "Left Arrow", 124: "Right Arrow", 125: "Down Arrow", 126: "Up Arrow",
            115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
            106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
            50: "` (backtick)", 10: "§ (ISO key)", 27: "-", 24: "=", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'", 43: ",", 47: ".", 44: "/"
        ]
        return names[code] ?? "Key code \(code)"
    }
}
