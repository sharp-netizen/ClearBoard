import Foundation
import Cocoa

/// Controller for managing passthrough (click-through) mode on the overlay window
final class PassthroughController: ObservableObject {
    @Published var isPassthrough: Bool = false {
        didSet {
            updatePassthroughState()
        }
    }
    
    private weak var overlayWindow: NSWindow?
    
    init(overlayWindow: NSWindow? = nil) {
        self.overlayWindow = overlayWindow
    }
    
    /// Set the overlay window reference
    func setOverlayWindow(_ window: NSWindow) {
        self.overlayWindow = window
        // Apply current state to new window
        updatePassthroughState()
    }
    
    /// Toggle passthrough mode
    func toggle() {
        isPassthrough.toggle()
    }
    
    /// Enable passthrough mode
    func enable() {
        isPassthrough = true
    }
    
    /// Disable passthrough mode
    func disable() {
        isPassthrough = false
    }
    
    /// Update the window's passthrough state
    private func updatePassthroughState() {
        guard let window = overlayWindow else { return }
        
        // Toggle mouse event handling
        window.ignoresMouseEvents = isPassthrough
        
        // Adjust window level based on mode
        if isPassthrough {
            // Lower window level to allow clicks to pass through
            window.level = .normal
        } else {
            // Raise window level to stay on top
            window.level = .screenSaver
        }
        
        // Post notification for other components
        NotificationCenter.default.post(
            name: .passthroughStateChanged,
            object: self,
            userInfo: ["isPassthrough": isPassthrough]
        )
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let passthroughStateChanged = Notification.Name("passthroughStateChanged")
}

// MARK: - Overlay Window Extension
extension NSWindow {
    /// Configure the window for ClearBoard overlay
    func configureForOverlay() {
        // Style mask for borderless panel
        self.styleMask = [.borderless, .nonactivatingPanel, .utilityWindow]
        
        // Level for staying on top
        self.level = .screenSaver
        
        // Transparent background
        self.backgroundColor = .clear
        self.isOpaque = false
        
        // Don't show in Expose/Spaces
        self.collectionBehavior = [.stationary, .ignoresCycle]
        
        // Enable shadow
        self.hasShadow = true
    }
    
    /// Toggle passthrough mode
    func setPassthrough(_ enabled: Bool) {
        self.ignoresMouseEvents = enabled
        self.level = enabled ? .normal : .screenSaver
    }
}
