import Cocoa
import Carbon


final class HotkeyMonitor: HotkeyMonitoring, @unchecked Sendable {
    var onPress: (@Sendable () -> Void)?
    var onRelease: (@Sendable () -> Void)?
    
    private var hotkeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    nonisolated(unsafe) private static var current: HotkeyMonitor?
    
    private let hotkeyID = EventHotKeyID(signature: 0x5746_4C57, id: 1) // "WFLW"
    
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    private var isRightOptPressed = false
    
    func register(preset: AppSettings.HotkeyPreset) throws {
        unregister()
        HotkeyMonitor.current = self
        
        switch preset {
        case .cmdShiftSpace, .ctrlOptSpace:
            try registerCarbon(preset: preset)
        case .rightOpt:
            registerNSEvent()
        }
    }
    
    private func registerCarbon(preset: AppSettings.HotkeyPreset) throws {
        let keyCode: UInt32 = 49 // Space
        let modifiers: UInt32
        
        switch preset {
        case .cmdShiftSpace:
            modifiers = UInt32(cmdKey | shiftKey)
        case .ctrlOptSpace:
            modifiers = UInt32(controlKey | optionKey)
        default:
            modifiers = 0
        }
        
        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        
        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, _) -> OSStatus in
                guard let event else { return OSStatus(eventNotHandledErr) }
                let kind = GetEventKind(event)
                if kind == UInt32(kEventHotKeyPressed) {
                    HotkeyMonitor.current?.onPress?()
                } else if kind == UInt32(kEventHotKeyReleased) {
                    HotkeyMonitor.current?.onRelease?()
                }
                return noErr
            },
            eventTypes.count,
            &eventTypes,
            nil,
            &handlerRef
        )
        
        guard status == noErr else {
            throw NSError(domain: "WhisperFly", code: 20, userInfo: [NSLocalizedDescriptionKey: "Failed to install hotkey handler: \(status)"])
        }
        self.handlerRef = handlerRef
        
        var id = hotkeyID
        var ref: EventHotKeyRef?
        let regStatus = RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &ref)
        
        guard regStatus == noErr else {
            throw NSError(domain: "WhisperFly", code: 21, userInfo: [NSLocalizedDescriptionKey: "Failed to register hotkey: \(regStatus)"])
        }
        self.hotkeyRef = ref
    }
    
    private func registerNSEvent() {
        let handler: @Sendable (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            // kVK_RightOption is 61
            if event.keyCode == 61 {
                let isPressed = event.modifierFlags.contains(.option)
                if isPressed && !self.isRightOptPressed {
                    self.isRightOptPressed = true
                    self.onPress?()
                } else if !isPressed && self.isRightOptPressed {
                    self.isRightOptPressed = false
                    self.onRelease?()
                }
            }
        }
        
        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { event in
            handler(event)
        }
        
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            handler(event)
            return event
        }
    }
    
    func unregister() {
        // Unregister Carbon
        if let ref = hotkeyRef {
            UnregisterEventHotKey(ref)
            hotkeyRef = nil
        }
        if let handler = handlerRef {
            RemoveEventHandler(handler)
            handlerRef = nil
        }
        
        // Unregister NSEvent
        if let global = globalEventMonitor {
            NSEvent.removeMonitor(global)
            globalEventMonitor = nil
        }
        if let local = localEventMonitor {
            NSEvent.removeMonitor(local)
            localEventMonitor = nil
        }
        
        isRightOptPressed = false
        
        if HotkeyMonitor.current === self {
            HotkeyMonitor.current = nil
        }
    }
    
    deinit {
        unregister()
    }
}
