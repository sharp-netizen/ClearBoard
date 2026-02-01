import SwiftUI
import Carbon
import Combine

// MARK: - Hotkey Configuration
struct HotkeyConfig {
    let modifiers: CGEventFlags
    let action: () -> Void
    
    func matches(flags: CGEventFlags) -> Bool {
        let hasRequiredModifiers = (flags.rawValue & modifiers.rawValue) == modifiers.rawValue
        return hasRequiredModifiers
    }
}

// MARK: - Hotkey Manager (macOS)
final class HotkeyManager: ObservableObject {
    static let shared = HotkeyManager()
    
    // Published events for other managers to subscribe to
    @Published var toggleOverlay = false
    @Published var clearCanvas = false
    @Published var undoAction = false
    @Published var redoAction = false
    @Published var passthroughToggle = false
    @Published var exportAction = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    
    private init() {
        setupEventTap()
    }
    
    deinit {
        if let tap = eventTap {
            CFMachPortInvalidate(tap)
        }
    }
    
    // MARK: - Setup
    private func setupEventTap() {
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else {
                    return Unmanaged.passRetained(event)
                }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handleEventTap(type: type, event: event)
            },
            userInfo: nil
        ) else {
            // Event tap failed - this can happen in sandboxed apps
            // The app will still work, just without global hotkeys
            print("ClearBoard: Event tap not available (sandboxed or permission denied)")
            return
        }
        
        eventTap = tap
        
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    
    private func handleEventTap(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        guard type == .keyDown else {
            return Unmanaged.passRetained(event)
        }
        
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        
        if keyCode == UInt16(kVK_ANSI_O) && flags == [.maskCommand, .maskShift] {
            toggleOverlay.toggle()
            return nil
        }
        if keyCode == UInt16(kVK_ANSI_C) && flags == [.maskCommand, .maskShift] {
            clearCanvas.toggle()
            return nil
        }
        if keyCode == UInt16(kVK_ANSI_Z) && flags == [.maskCommand, .maskShift] {
            undoAction.toggle()
            return nil
        }
        if keyCode == UInt16(kVK_ANSI_Z) && flags == [.maskCommand, .maskShift, .maskControl] {
            redoAction.toggle()
            return nil
        }
        if keyCode == UInt16(kVK_ANSI_P) && flags == [.maskCommand, .maskShift] {
            passthroughToggle.toggle()
            return nil
        }
        if keyCode == UInt16(kVK_ANSI_E) && flags == [.maskCommand, .maskShift] {
            exportAction.toggle()
            return nil
        }
        
        return Unmanaged.passRetained(event)
    }
    
    // MARK: - Public API
    func unregisterAll() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
    }
}

// MARK: - Keyboard Shortcuts Helper
enum KeyboardShortcut {
    case toggleOverlay
    case clearCanvas
    case undo
    case redo
    case togglePassthrough
    case export
    
    var defaultKeyCode: UInt16 {
        switch self {
        case .toggleOverlay: return UInt16(kVK_ANSI_O)
        case .clearCanvas: return UInt16(kVK_ANSI_C)
        case .undo: return UInt16(kVK_ANSI_Z)
        case .redo: return UInt16(kVK_ANSI_Z)
        case .togglePassthrough: return UInt16(kVK_ANSI_P)
        case .export: return UInt16(kVK_ANSI_E)
        }
    }
    
    var defaultModifiers: CGEventFlags {
        switch self {
        case .toggleOverlay: return [.maskCommand, .maskShift]
        case .clearCanvas: return [.maskCommand, .maskShift]
        case .undo: return [.maskCommand, .maskShift]
        case .redo: return [.maskCommand, .maskShift, .maskControl]
        case .togglePassthrough: return [.maskCommand, .maskShift]
        case .export: return [.maskCommand, .maskShift]
        }
    }
    
    var displayString: String {
        var parts: [String] = []
        
        if defaultModifiers.contains(.maskCommand) { parts.append("⌘") }
        if defaultModifiers.contains(.maskAlternate) { parts.append("⌥") }
        if defaultModifiers.contains(.maskControl) { parts.append("⌃") }
        if defaultModifiers.contains(.maskShift) { parts.append("⇧") }
        
        let key = KeyCodeMap[defaultKeyCode] ?? "?"
        parts.append(key)
        
        return parts.joined()
    }
}

// MARK: - Key Code Map
let KeyCodeMap: [UInt16: String] = [
    UInt16(kVK_ANSI_A): "A",
    UInt16(kVK_ANSI_B): "B",
    UInt16(kVK_ANSI_C): "C",
    UInt16(kVK_ANSI_D): "D",
    UInt16(kVK_ANSI_E): "E",
    UInt16(kVK_ANSI_F): "F",
    UInt16(kVK_ANSI_G): "G",
    UInt16(kVK_ANSI_H): "H",
    UInt16(kVK_ANSI_I): "I",
    UInt16(kVK_ANSI_J): "J",
    UInt16(kVK_ANSI_K): "K",
    UInt16(kVK_ANSI_L): "L",
    UInt16(kVK_ANSI_M): "M",
    UInt16(kVK_ANSI_N): "N",
    UInt16(kVK_ANSI_O): "O",
    UInt16(kVK_ANSI_P): "P",
    UInt16(kVK_ANSI_Q): "Q",
    UInt16(kVK_ANSI_R): "R",
    UInt16(kVK_ANSI_S): "S",
    UInt16(kVK_ANSI_T): "T",
    UInt16(kVK_ANSI_U): "U",
    UInt16(kVK_ANSI_V): "V",
    UInt16(kVK_ANSI_W): "W",
    UInt16(kVK_ANSI_X): "X",
    UInt16(kVK_ANSI_Y): "Y",
    UInt16(kVK_ANSI_Z): "Z",
    UInt16(kVK_ANSI_0): "0",
    UInt16(kVK_ANSI_1): "1",
    UInt16(kVK_ANSI_2): "2",
    UInt16(kVK_ANSI_3): "3",
    UInt16(kVK_ANSI_4): "4",
    UInt16(kVK_ANSI_5): "5",
    UInt16(kVK_ANSI_6): "6",
    UInt16(kVK_ANSI_7): "7",
    UInt16(kVK_ANSI_8): "8",
    UInt16(kVK_ANSI_9): "9",
    UInt16(kVK_Return): "↵",
    UInt16(kVK_Escape): "⎋",
    UInt16(kVK_Delete): "⌫",
    UInt16(kVK_Tab): "⇥",
    UInt16(kVK_Space): " ",
    UInt16(kVK_ANSI_Minus): "-",
    UInt16(kVK_ANSI_Equal): "=",
    UInt16(kVK_ANSI_LeftBracket): "[",
    UInt16(kVK_ANSI_RightBracket): "]",
    UInt16(kVK_ANSI_Backslash): "\\",
    UInt16(kVK_ANSI_Semicolon): ";",
    UInt16(kVK_ANSI_Quote): "'",
    UInt16(kVK_ANSI_Grave): "`",
    UInt16(kVK_ANSI_Comma): ",",
    UInt16(kVK_ANSI_Period): ".",
    UInt16(kVK_ANSI_Slash): "/",
    UInt16(kVK_F1): "F1",
    UInt16(kVK_F2): "F2",
    UInt16(kVK_F3): "F3",
    UInt16(kVK_F4): "F4",
    UInt16(kVK_F5): "F5",
    UInt16(kVK_F6): "F6",
    UInt16(kVK_F7): "F7",
    UInt16(kVK_F8): "F8",
    UInt16(kVK_F9): "F9",
    UInt16(kVK_F10): "F10",
    UInt16(kVK_F11): "F11",
    UInt16(kVK_F12): "F12"
]
