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
        // Convert point to toolbar's coordinate system
        guard let toolbar = toolbarView else {
            return super.hitTest(point)
        }
        
        let toolbarPoint = convert(point, to: toolbar)
        
        // Check if point is within toolbar bounds
        if toolbar.bounds.contains(toolbarPoint) {
            // Convert to toolbar's coordinate space and let toolbar handle it
            return toolbar.hitTest(toolbarPoint)
        }
        
        // Point is outside toolbar - let canvas handle it
        return super.hitTest(point)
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
    }
    
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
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
        if isPassthrough {
            overlayWindow?.orderBack(nil)
        } else {
            overlayWindow?.orderFrontRegardless()
        }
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
        
        let window = OverlayWindow(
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
        
        // Simple toolbar at BOTTOM - top layer (receives clicks first)
        // GREEN background to make it very visible!
        let toolbarView = NSView(frame: NSRect(x: (contentRect.width - 400) / 2, y: 30, width: 400, height: 50))
        toolbarView.wantsLayer = true
        toolbarView.layer?.backgroundColor = NSColor(red: 0.2, green: 0.6, blue: 0.2, alpha: 0.95).cgColor
        toolbarView.layer?.cornerRadius = 10
        toolbarView.layer?.borderWidth = 2
        toolbarView.layer?.borderColor = NSColor.white.cgColor
        containerView.toolbarView = toolbarView
        containerView.addSubview(toolbarView)
        
        // Add label ABOVE toolbar
        let label = NSTextField(labelWithString: "ClearBoard | Cmd+Z=Undo | Cmd+Shift+Z=Redo | ESC=End | Click toolbar below:")
        label.frame = NSRect(x: 0, y: 85, width: contentRect.width, height: 20)
        label.textColor = NSColor.white
        label.alignment = .center
        label.font = NSFont.boldSystemFont(ofSize: 14)
        containerView.addSubview(label)
        
        // Add toolbar buttons
        addToolbarButtons(to: toolbarView, window: window)
        
        overlayWindow = window
    }
    
    private func addToolbarButtons(to toolbarView: NSView, window: NSWindow) {
        var x: CGFloat = 15
        let y: CGFloat = 13
        let size: CGFloat = 24
        
        // Draw/Passthrough toggle
        let passthroughBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        passthroughBtn.image = NSImage(named: "hand.draw")
        passthroughBtn.imageScaling = .scaleProportionallyDown
        passthroughBtn.bezelStyle = .texturedSquare
        passthroughBtn.isBordered = false
        passthroughBtn.action = #selector(togglePassthroughAction)
        passthroughBtn.target = self
        passthroughBtn.tag = 0
        passthroughBtn.toolTip = "Toggle Passthrough"
        passthroughBtn.sendAction(on: [.leftMouseDown, .leftMouseUp])
        toolbarView.addSubview(passthroughBtn)
        x += size + 8
        
        // Colors - with borders, LARGER
        let colors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple, .white]
        for color in colors {
            let btn = NSButton(frame: NSRect(x: x, y: y + 8, width: 18, height: 18))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 6
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor.black.cgColor
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.action = #selector(selectColor(_:))
            btn.target = self
            btn.toolTip = "Color"
            btn.sendAction(on: [.leftMouseDown, .leftMouseUp])
            toolbarView.addSubview(btn)
            x += 22
        }
        
        x += 8
        
        // Undo
        let undoBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        undoBtn.image = NSImage(named: "arrow.uturn.backward")
        undoBtn.imageScaling = .scaleProportionallyDown
        undoBtn.bezelStyle = .texturedSquare
        undoBtn.isBordered = false
        undoBtn.action = #selector(undoAction)
        undoBtn.target = self
        undoBtn.toolTip = "Undo (Cmd+Z)"
        undoBtn.sendAction(on: [.leftMouseDown, .leftMouseUp])
        toolbarView.addSubview(undoBtn)
        x += size + 5
        
        // Clear
        let clearBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        clearBtn.image = NSImage(named: "trash")
        clearBtn.imageScaling = .scaleProportionallyDown
        clearBtn.bezelStyle = .texturedSquare
        clearBtn.isBordered = false
        clearBtn.contentTintColor = .white
        clearBtn.action = #selector(clearAction)
        clearBtn.target = self
        clearBtn.toolTip = "Clear All"
        clearBtn.sendAction(on: [.leftMouseDown, .leftMouseUp])
        toolbarView.addSubview(clearBtn)
        x += size + 8
        
        // Close
        let closeBtn = NSButton(frame: NSRect(x: x, y: y, width: size, height: size))
        closeBtn.image = NSImage(named: "xmark.circle.fill")
        closeBtn.imageScaling = .scaleProportionallyDown
        closeBtn.bezelStyle = .texturedSquare
        closeBtn.isBordered = false
        closeBtn.contentTintColor = .white
        closeBtn.action = #selector(closeAction)
        closeBtn.target = self
        closeBtn.toolTip = "Close Overlay"
        closeBtn.sendAction(on: [.leftMouseDown, .leftMouseUp])
        toolbarView.addSubview(closeBtn)
    }
    
    @objc private func togglePassthroughAction(_ sender: NSButton) {
        sender.tag = sender.tag == 0 ? 1 : 0
        sender.image = NSImage(named: sender.tag == 0 ? "hand.draw" : "hand.point.up.left")
        togglePassthrough()
    }
    
    @objc private func selectColor(_ sender: NSButton) {
        let colors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple, .white]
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
