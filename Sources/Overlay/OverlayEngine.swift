import SwiftUI
import Combine

// MARK: - Overlay Engine (Platform-Agnostic Protocol)
protocol OverlayEngineProtocol: AnyObject {
    var isActive: Bool { get }
    func activate()
    func deactivate()
    func toggle()
}

// MARK: - Toolbar Container (for hitTest)
final class ToolbarContainerView: NSView {
    weak var toolbarView: NSView?
    
    override func hitTest(_ point: CGPoint) -> NSView? {
        // First check if point is in toolbar area
        if let toolbar = toolbarView {
            let toolbarPoint = convert(point, to: toolbar)
            if toolbar.bounds.contains(toolbarPoint) {
                return toolbar.hitTest(toolbarPoint)
            }
        }
        // Otherwise let canvas handle it
        return super.hitTest(point)
    }
}

// MARK: - macOS Implementation
#if os(macOS)
import AppKit

final class OverlayEngine: NSObject, ObservableObject {
    static let shared = OverlayEngine()
    
    @Published private(set) var isActive = false
    @Published private(set) var isPassthrough = false
    
    private var overlayWindow: NSWindow?
    private var statusItem: NSStatusItem?
    
    private override init() {
        super.init()
        setupStatusBar()
    }
    
    func activate() {
        guard !isActive else { return }
        createOverlayWindow()
        overlayWindow?.orderFrontRegardless()
        isActive = true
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
        if let canvasView = overlayWindow?.contentView?.subviews.first(where: { $0 is DrawingCanvasViewWrapper }) as? DrawingCanvasViewWrapper {
            canvasView.isPassthroughMode = isPassthrough
        }
        overlayWindow?.alphaValue = isPassthrough ? 0.3 : 1.0
    }
    
    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.image = NSImage(named: "scribble.variable")
            button.action = #selector(statusBarClicked)
            button.target = self
        }
    }
    
    @objc private func statusBarClicked() {
        toggle()
    }
    
    private func createOverlayWindow() {
        let contentRect = NSScreen.main?.frame ?? .zero
        
        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.ignoresMouseEvents = false
        
        // Simple container view with hitTest override
        let containerView = ToolbarContainerView(frame: contentRect)
        window.contentView = containerView
        
        // Canvas view - bottom layer
        let canvasView = DrawingCanvasViewWrapper(frame: contentRect)
        canvasView.isPassthroughMode = isPassthrough
        containerView.addSubview(canvasView)
        
        // Simple toolbar at bottom - top layer (receives clicks first)
        let toolbarView = NSView(frame: NSRect(x: (contentRect.width - 400) / 2, y: 40, width: 400, height: 50))
        toolbarView.wantsLayer = true
        toolbarView.layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.9).cgColor
        toolbarView.layer?.cornerRadius = 10
        containerView.toolbarView = toolbarView
        containerView.addSubview(toolbarView)
        
        // Add toolbar buttons
        addToolbarButtons(to: toolbarView, window: window)
        
        overlayWindow = window
    }
    
    private func addToolbarButtons(to toolbarView: NSView, window: NSWindow) {
        var x: CGFloat = 15
        let y: CGFloat = 12
        let size: CGFloat = 26
        
        // Draw/Passthrough toggle
        let passthroughBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        passthroughBtn.image = NSImage(named: "hand.draw")
        passthroughBtn.bezelStyle = .texturedSquare
        passthroughBtn.isBordered = false
        passthroughBtn.action = #selector(togglePassthroughAction)
        passthroughBtn.target = self
        passthroughBtn.tag = 0
        toolbarView.addSubview(passthroughBtn)
        x += size + 10
        
        // Colors
        let colors: [NSColor] = [.red, .orange, .yellow, .green, .blue, .purple, .white]
        for color in colors {
            let btn = NSButton(frame: NSRect(x: x, y: y + 5, width: 16, height: 16))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 6
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.action = #selector(selectColor(_:))
            btn.target = self
            toolbarView.addSubview(btn)
            x += 20
        }
        
        x += 10
        
        // Undo
        let undoBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        undoBtn.image = NSImage(named: "arrow.uturn.backward")
        undoBtn.bezelStyle = .texturedSquare
        undoBtn.isBordered = false
        undoBtn.action = #selector(undoAction)
        undoBtn.target = self
        toolbarView.addSubview(undoBtn)
        x += size + 5
        
        // Clear
        let clearBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        clearBtn.image = NSImage(named: "trash")
        clearBtn.bezelStyle = .texturedSquare
        clearBtn.isBordered = false
        clearBtn.contentTintColor = .systemRed
        clearBtn.action = #selector(clearAction)
        clearBtn.target = self
        toolbarView.addSubview(clearBtn)
        x += size + 10
        
        // Close
        let closeBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        closeBtn.image = NSImage(named: "xmark.circle.fill")
        closeBtn.bezelStyle = .texturedSquare
        closeBtn.isBordered = false
        closeBtn.contentTintColor = .secondaryLabelColor
        closeBtn.action = #selector(closeAction)
        closeBtn.target = self
        toolbarView.addSubview(closeBtn)
    }
    
    @objc private func togglePassthroughAction(_ sender: NSButton) {
        sender.tag = sender.tag == 0 ? 1 : 0
        sender.image = NSImage(named: sender.tag == 0 ? "hand.draw" : "hand.point.up.left")
        togglePassthrough()
    }
    
    @objc private func selectColor(_ sender: NSButton) {
        let colors: [NSColor] = [.red, .orange, .yellow, .green, .blue, .purple, .white]
        if sender.tag >= 0 && sender.tag < colors.count {
            DrawingManager.shared.strokeSettings.color = colors[sender.tag].cgColor
        }
    }
    
    @objc private func undoAction() {
        DrawingManager.shared.undo()
    }
    
    @objc private func clearAction() {
        DrawingManager.shared.clear()
    }
    
    @objc private func closeAction() {
        deactivate()
    }
}
#endif
