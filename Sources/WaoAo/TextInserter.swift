import Cocoa
import CoreGraphics

/// Types text into whatever app is focused, as if from a keyboard.
/// Uses Unicode key events (works for Thai) and leaves the clipboard alone.
/// Needs the "Accessibility" permission.
enum TextInserter {
    static var isAllowed: Bool { AXIsProcessTrusted() }

    static func type(_ text: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        let units = Array(text.utf16)
        var index = 0

        while index < units.count {
            var end = min(index + 16, units.count)
            // Never split a surrogate pair across two events.
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
            var chunk = Array(units[index..<end])

            for keyDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: keyDown) else { continue }
                event.flags = []   // don't inherit a still-held Fn/modifier
                event.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                event.post(tap: .cghidEventTap)
            }
            index = end
            usleep(3_000)
        }
    }

    static func backspace(_ count: Int) {
        guard count > 0 else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        for _ in 0..<count {
            for keyDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 51, keyDown: keyDown) else { continue }
                event.flags = []
                event.post(tap: .cghidEventTap)
            }
            usleep(2_000)
        }
    }

    /// Fallback when Accessibility isn't granted: put the text on the clipboard.
    static func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
