import SwiftUI
import Combine

// MARK: - Overlay Engine (Platform-Agnostic Protocol)
protocol OverlayEngineProtocol: AnyObject {
    var isActive: Bool { get }
    func activate()
    func deactivate()
    func toggle()
}

// MARK: - Passthrough Container View
#if os(macOS)
final class PassthroughContainerView: NSView {
    weak var toolbarView: NSView?
    var isPassthroughMode = false
    
    override func hitTest(_ point: CGPoint) -> NSView? {
        // In passthrough mode, only allow clicks on the toolbar area
        if isPassthroughMode {
            if let toolbar = toolbarView {
                // Convert point to toolbar's coordinate system
                let toolbarPoint = convert(point, to: toolbar)
                // Check if point is within toolbar bounds
                if toolbar.bounds.contains(toolbarPoint) {
                    return toolbar.hitTest(toolbarPoint)
                }
            }
            // Click is not on toolbar - pass through to apps below
            return nil
        }
        // Normal mode - let subviews handle events normally
        return super.hitTest(point)
    }
}
#endif

// MARK: - macOS Implementation
#if os(macOS)
import AppKit

final class OverlayEngine: NSObject, ObservableObject {
    static let shared = OverlayEngine()
    
    @Published private(set) var isActive = false
    @Published private(set) var isPassthrough = false
    
    private var overlayWindow: NSWindow?
    private var windowController: NSWindowController?
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()
    private var canvasHostingView: NSView?
    
    private override init() {
        super.init()
        setupStatusBar()
        // Defer hotkey setup to avoid any issues during launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.setupHotkeys()
        }
    }
    
    // MARK: - Public Methods
    func activate() {
        guard !isActive else { return }
        createOverlayWindow()
        overlayWindow?.orderFrontRegardless()
        isActive = true
        updatePassthroughState()
    }
    
    func deactivate() {
        overlayWindow?.orderOut(nil)
        overlayWindow = nil
        isActive = false
    }
    
    func toggle() {
        if isActive {
            deactivate()
        } else {
            activate()
        }
    }
    
    func togglePassthrough() {
        isPassthrough.toggle()
        updatePassthroughState()
    }
    
    func refreshWindowLevel() {
        overlayWindow?.level = .screenSaver
    }
    
    func clearDrawing() {
        // Forward to drawing manager
        DrawingManager.shared.clear()
    }
    
    func undo() {
        DrawingManager.shared.undo()
    }
    
    func redo() {
        DrawingManager.shared.redo()
    }
    
    // MARK: - Private Methods
    private func createOverlayWindow() {
        let contentRect = NSScreen.main?.frame ?? .zero
        
        let window = OverlayWindow(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        
        // Create a container view that holds both canvas and toolbar
        let containerView = PassthroughContainerView(frame: contentRect)
        containerView.wantsLayer = true
        window.contentView = containerView
        
        // Create the canvas using DrawingCanvasViewWrapper
        let canvasView = DrawingCanvasViewWrapper(frame: contentRect)
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(canvasView)
        canvasHostingView = canvasView
        
        // Create the toolbar
        let toolbarHost = ToolbarHost()
        containerView.addSubview(toolbarHost)
        toolbarHost.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            // Canvas fills the entire screen
            canvasView.topAnchor.constraint(equalTo: containerView.topAnchor),
            canvasView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            canvasView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
            
            // Toolbar in top-right corner
            toolbarHost.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 20),
            toolbarHost.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            toolbarHost.widthAnchor.constraint(greaterThanOrEqualToConstant: 300),
            toolbarHost.heightAnchor.constraint(equalToConstant: 48)
        ])
        
        // Store toolbar reference for hit testing
        (containerView as? PassthroughContainerView)?.toolbarView = toolbarHost
        
        window.ignoresMouseEvents = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.isReleasedWhenClosed = false
        
        overlayWindow = window
    }
    
    private func updatePassthroughState() {
        // Update passthrough mode on container view
        if let containerView = overlayWindow?.contentView as? PassthroughContainerView {
            containerView.isPassthroughMode = isPassthrough
        }
        if let canvasView = canvasHostingView as? DrawingCanvasViewWrapper {
            canvasView.isPassthroughMode = isPassthrough
        }
        
        // Visual feedback - dim the canvas when in passthrough mode
        if isPassthrough {
            overlayWindow?.alphaValue = 0.3
        } else {
            overlayWindow?.alphaValue = 1.0
        }
    }
    
    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "scribble.variable", accessibilityDescription: "ClearBoard")
            button.action = #selector(statusBarClicked)
            button.target = self
        }
    }
    
    private func setupHotkeys() {
        HotkeyManager.shared.$toggleOverlay
            .sink { [weak self] _ in self?.toggle() }
            .store(in: &cancellables)
        
        HotkeyManager.shared.$clearCanvas
            .sink { [weak self] _ in self?.clearDrawing() }
            .store(in: &cancellables)
        
        HotkeyManager.shared.$undoAction
            .sink { [weak self] _ in self?.undo() }
            .store(in: &cancellables)
        
        HotkeyManager.shared.$passthroughToggle
            .sink { [weak self] _ in self?.togglePassthrough() }
            .store(in: &cancellables)
    }
    
    @objc private func statusBarClicked() {
        toggle()
    }
}

// MARK: - Overlay Window
final class OverlayWindow: NSWindow {
    override init(contentRect: NSRect, styleMask: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)
        
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.isMovableByWindowBackground = false
        self.titlebarAppearsTransparent = true
        self.titleVisibility = .hidden
    }
    
    override var canBecomeKey: Bool { !isPassthrough }
    override var canBecomeMain: Bool { !isPassthrough }
    
    private var isPassthrough: Bool {
        get { ignoresMouseEvents }
        set { ignoresMouseEvents = newValue }
    }
}

// MARK: - NSHostingView Extension
extension NSHostingView {
    func edgesEqualTo(_ otherView: NSView) {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: otherView.topAnchor),
            leadingAnchor.constraint(equalTo: otherView.leadingAnchor),
            trailingAnchor.constraint(equalTo: otherView.trailingAnchor),
            bottomAnchor.constraint(equalTo: otherView.bottomAnchor)
        ])
    }
}

#endif

// MARK: - iPadOS Implementation
#if os(iOS)
final class OverlayEngine: ObservableObject {
    static let shared = OverlayEngine()
    
    @Published private(set) var isActive = false
    @Published private(set) var isPassthrough = false
    @Published var overlayWindow: UIWindow?
    
    private override init() {}
    
    func activate() {
        guard !isActive else { return }
        
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.windowLevel = .alert + 1
        window.backgroundColor = .clear
        window.rootViewController = OverlayHostingController()
        
        window.makeKeyAndVisible()
        overlayWindow = window
        isActive = true
    }
    
    func deactivate() {
        overlayWindow?.isHidden = true
        overlayWindow = nil
        isActive = false
    }
    
    func toggle() {
        if isActive {
            deactivate()
        } else {
            activate()
        }
    }
    
    func togglePassthrough() {
        isPassthrough.toggle()
    }
}

// MARK: - Overlay Hosting Controller
final class OverlayHostingController: UIHostingController<OverlayView> {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

#endif
