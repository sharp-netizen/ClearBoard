import SwiftUI
import Carbon
import Combine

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
    private var cancellables = Set<AnyCancellable>()
    
    private let hotkeyMap: [UInt16: HotkeyConfig] = [
        kVK_ANSI_O: HotkeyConfig(
            modifiers: [.command, .shift],
            action: { self.toggleOverlay.toggle() }
        ),
        kVK_ANSI_C: HotkeyConfig(
            modifiers: [.command, .shift],
            action: { self.clearCanvas.toggle() }
        ),
        kVK_ANSI_Z: HotkeyConfig(
            modifiers: [.command, .shift],
            action: { self.undoAction.toggle() }
        ),
        kVK_ANSI_Z: HotkeyConfig(
            modifiers: [.command, .shift, .control],
            action: { self.redoAction.toggle() }
        ),
        kVK_ANSI_P: HotkeyConfig(
            modifiers: [.command, .shift],
            action: { self.passthroughToggle.toggle() }
        ),
        kVK_ANSI_E: HotkeyConfig(
            modifiers: [.command, .shift],
            action: { self.exportAction.toggle() }
        )
    ]
    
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
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: eventTapCallback,
            refCon: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            print("Failed to create event tap")
            return
        }
        
        eventTap = tap
        
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        
        // Start listening
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    
    // MARK: - Public API
    func registerCustomHotkey(keyCode: UInt16, modifiers: CGEventFlags, action: @escaping () -> Void) {
        // Allow users to customize hotkeys via Settings
    }
    
    func unregisterAll() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
    }
    
    // MARK: - Callbacks
    private let eventTapCallback: CGEventTapCallBack = { proxy, type, event, refcon in
        guard type == .keyDown else { return Unmanaged.passRetained(event).takeUnretainedValue() }
        
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        
        guard let hotkeyManager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue(),
              let config = hotkeyManager.hotkeyMap[keyCode] else {
            return Unmanaged.passRetained(event).takeUnretainedValue()
        }
        
        if config.matches(flags: flags) {
            config.action()
            return nil // Consume the event
        }
        
        return Unmanaged.passRetained(event).takeUnretainedValue()
    }
}

// MARK: - Hotkey Configuration
struct HotkeyConfig {
    let modifiers: CGEventFlags
    let action: () -> Void
    
    func matches(flags: CGEventFlags) -> Bool {
        // Check if modifier flags match
        let hasRequiredModifiers = (flags.rawValue & modifiers.rawValue) == modifiers.rawValue
        return hasRequiredModifiers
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
        case .toggleOverlay: return kVK_ANSI_O
        case .clearCanvas: return kVK_ANSI_C
        case .undo: return kVK_ANSI_Z
        case .redo: return kVK_ANSI_Z
        case .togglePassthrough: return kVK_ANSI_P
        case .export: return kVK_ANSI_E
        }
    }
    
    var defaultModifiers: CGEventFlags {
        switch self {
        case .toggleOverlay: return [.command, .shift]
        case .clearCanvas: return [.command, .shift]
        case .undo: return [.command, .shift]
        case .redo: return [.command, .shift, .control]
        case .togglePassthrough: return [.command, .shift]
        case .export: return [.command, .shift]
        }
    }
    
    var displayString: String {
        var parts: [String] = []
        
        if defaultModifiers.contains(.command) { parts.append("⌘") }
        if defaultModifiers.contains(.option) { parts.append("⌥") }
        if defaultModifiers.contains(.control) { parts.append("⌃") }
        if defaultModifiers.contains(.shift) { parts.append("⇧") }
        
        let key = KeyCodeMap[defaultKeyCode] ?? "?"
        parts.append(key)
        
        return parts.joined()
    }
}

// MARK: - Key Code Map
let KeyCodeMap: [UInt16: String] = [
    kVK_ANSI_A: "A",
    kVK_ANSI_B: "B",
    kVK_ANSI_C: "C",
    kVK_ANSI_D: "D",
    kVK_ANSI_E: "E",
    kVK_ANSI_F: "F",
    kVK_ANSI_G: "G",
    kVK_ANSI_H: "H",
    kVK_ANSI_I: "I",
    kVK_ANSI_J: "J",
    kVK_ANSI_K: "K",
    kVK_ANSI_L: "L",
    kVK_ANSI_M: "M",
    kVK_ANSI_N: "N",
    kVK_ANSI_O: "O",
    kVK_ANSI_P: "P",
    kVK_ANSI_Q: "Q",
    kVK_ANSI_R: "R",
    kVK_ANSI_S: "S",
    kVK_ANSI_T: "T",
    kVK_ANSI_U: "U",
    kVK_ANSI_V: "V",
    kVK_ANSI_W: "W",
    kVK_ANSI_X: "X",
    kVK_ANSI_Y: "Y",
    kVK_ANSI_Z: "Z",
    kVK_ANSI_0: "0",
    kVK_ANSI_1: "1",
    kVK_ANSI_2: "2",
    kVK_ANSI_3: "3",
    kVK_ANSI_4: "4",
    kVK_ANSI_5: "5",
    kVK_ANSI_6: "6",
    kVK_ANSI_7: "7",
    kVK_ANSI_8: "8",
    kVK_ANSI_9: "9",
    kVK_Return: "↵",
    kVK_Escape: "⎋",
    kVK_Delete: "⌫",
    kVK_Tab: "⇥",
    kVK_Space: " ",
    kVK_ANSI_Minus: "-",
    kVK_ANSI_Equal: "=",
    kVK_ANSI_LeftBracket: "[",
    kVK_ANSI_RightBracket: "]",
    kVK_ANSI_Backslash: "\\",
    kVK_ANSI_Semicolon: ";",
    kVK_ANSI_Quote: "'",
    kVK_ANSI_Grave: "`",
    kVK_ANSI_Comma: ",",
    kVK_ANSI_Period: ".",
    kVK_ANSI_Slash: "/",
    kVK_F1: "F1",
    kVK_F2: "F2",
    kVK_F3: "F3",
    kVK_F4: "F4",
    kVK_F5: "F5",
    kVK_F6: "F6",
    kVK_F7: "F7",
    kVK_F8: "F8",
    kVK_F9: "F9",
    kVK_F10: "F10",
    kVK_F11: "F11",
    kVK_F12: "F12"
]
