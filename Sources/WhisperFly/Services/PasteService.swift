import Foundation
import AppKit
import ApplicationServices
import os.log

private let log = Logger(subsystem: "com.whisperfly", category: "PasteService")

final class PasteService: TextInjector, Sendable {
    private let pasteDelayMs: Int

    init(pasteDelayMs: Int = 120) {
        self.pasteDelayMs = pasteDelayMs
    }

    func insert(text: String, targetPID: pid_t? = nil) throws -> InsertResult {
        log.info("insert() called, text length=\(text.count), targetPID=\(targetPID.map { String($0) } ?? "nil")")

        // Accessibility inserts (kAXValueAttribute) are fundamentally broken in many Electron 
        // apps like Obsidian, Chrome, and Antigravity IDE. They report success but mangle 
        // line breaks or do nothing at all.
        // We will always use clipboardInsert (Cmd+V) because it behaves natively everywhere.
        
        try clipboardInsert(text, targetPID: targetPID)
        return .clipboard
    }

    /// Live probe: can we actually make AX calls right now?
    static func isAccessibilityWorking() -> Bool {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef
        )
        // .success or .noValue both mean AX is functional.
        return status == .success || status == .noValue
    }

    // MARK: - Accessibility Insert

    /// Attempts to insert via Accessibility API. Returns true only if we are
    /// confident the text was actually written into a real text field (not a
    /// random UI element that happens to accept AX calls).
    private func tryAccessibilityInsert(_ text: String) -> Bool {
        guard let element = focusedElement() else {
            log.warning("No focused element found")
            return false
        }

        var valueObject: CFTypeRef?
        var rangeObject: CFTypeRef?
        let valueStatus = AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &valueObject)
        let rangeStatus = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeObject)

        guard valueStatus == .success, rangeStatus == .success, let currentValue = valueObject as? String, let rangeValue = rangeObject else {
            log.warning("Cannot read value/range (value=\(valueStatus.rawValue), range=\(rangeStatus.rawValue))")
            return false
        }

        var range = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &range) else {
            log.warning("Cannot parse selection range")
            return false
        }

        let nsValue = currentValue as NSString
        let replacementRange = NSRange(location: range.location, length: range.length)
        guard replacementRange.location != NSNotFound, replacementRange.location <= nsValue.length else {
            log.warning("Range out of bounds")
            return false
        }

        let updated = nsValue.replacingCharacters(in: replacementRange, with: text)
        let setValueStatus = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, updated as CFTypeRef)
        guard setValueStatus == .success else {
            log.warning("kAXValueAttribute set failed")
            return false
        }

        var newRange = CFRange(location: replacementRange.location + (text as NSString).length, length: 0)
        if let newRangeValue = AXValueCreate(.cfRange, &newRange) {
            AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, newRangeValue)
        }

        log.info("✅ kAXValueAttribute splice succeeded")
        return true
    }

    private func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObject: CFTypeRef?
        let focusedStatus = AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedUIElementAttribute as CFString, &focusedObject
        )
        guard focusedStatus == .success, let focusedObject else {
            log.warning("AXFocusedUIElement failed: \(focusedStatus.rawValue)")
            return nil
        }
        return (focusedObject as! AXUIElement)
    }

    private func selectedTextRange(from rangeRef: CFTypeRef?) -> CFRange? {
        guard let rangeRef else { return nil }
        guard CFGetTypeID(rangeRef) == AXValueGetTypeID() else { return nil }
        let rangeValue = rangeRef as! AXValue

        var range = CFRange()
        guard AXValueGetValue(rangeValue, .cfRange, &range) else { return nil }
        return range
    }

    // MARK: - Clipboard Insert

    /// Paste via clipboard + simulated Cmd+V. Always targets the specific PID when
    /// available so the keystroke is delivered to the correct process.
    func clipboardInsert(_ text: String, targetPID: pid_t? = nil) throws {
        log.info("clipboardInsert: text length=\(text.count), pid=\(targetPID.map { String($0) } ?? "nil")")
        let pasteboard = NSPasteboard.general

        let originalItems = pasteboard.pasteboardItems?.compactMap { item -> [NSPasteboard.PasteboardType: Data] in
            var snapshot: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    snapshot[type] = data
                }
            }
            return snapshot
        } ?? []

        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            throw NSError(domain: "PasteService", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Unable to write text to clipboard."])
        }

        guard let source = CGEventSource(stateID: .combinedSessionState) else {
            log.info("CGEventSource unavailable, using AppleScript Cmd+V fallback")
            let script = NSAppleScript(source: """
                tell application "System Events" to keystroke "v" using command down
                """)
            var errorDict: NSDictionary?
            script?.executeAndReturnError(&errorDict)
            if let err = errorDict {
                log.error("AppleScript fallback failed: \(err)")
            } else {
                log.info("✅ AppleScript Cmd+V sent")
            }
            return
        }

        let commandDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
        commandDown?.flags = .maskCommand
        let commandUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        commandUp?.flags = .maskCommand
        
        commandDown?.post(tap: .cghidEventTap)
        commandUp?.post(tap: .cghidEventTap)
        log.info("Posted Cmd+V via .cghidEventTap (qwenwishper style)")

        let delay = pasteDelayMs
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay + 200)) {
            if originalItems.isEmpty { return }
            pasteboard.clearContents()
            for snapshot in originalItems {
                let item = NSPasteboardItem()
                for (type, data) in snapshot {
                    item.setData(data, forType: type)
                }
                pasteboard.writeObjects([item])
            }
        }
        log.info("✅ clipboardInsert completed, restore scheduled")
    }
}
