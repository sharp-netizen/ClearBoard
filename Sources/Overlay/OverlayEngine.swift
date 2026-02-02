import SwiftUI
import Combine

// MARK: - Overlay Engine (Platform-Agnostic Protocol)
protocol OverlayEngineProtocol: AnyObject {
    var isActive: Bool { get }
    func activate()
    func deactivate()
    func toggle()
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
        
        // Container
        let containerView = NSView(frame: contentRect)
        window.contentView = containerView
        
        // Canvas
        let canvasView = DrawingCanvasViewWrapper(frame: contentRect)
        canvasView.isPassthroughMode = isPassthrough
        containerView.addSubview(canvasView)
        
        // Toolbar at TOP-RIGHT
        let toolbarView = NSView(frame: NSRect(x: contentRect.width - 300, y: contentRect.height - 70, width: 260, height: 50))
        toolbarView.wantsLayer = true
        toolbarView.layer?.backgroundColor = NSColor(white: 0.15, alpha: 0.95).cgColor
        toolbarView.layer?.cornerRadius = 10
        containerView.addSubview(toolbarView)
        
        // Add toolbar buttons (horizontal row)
        var bx: CGFloat = 15
        let by: CGFloat = 13
        let bsize: CGFloat = 24
        
        // Hand (passthrough)
        let handBtn = NSButton(frame: NSRect(x: bx, y: by, width: bsize, height: bsize))
        handBtn.image = NSImage(named: "hand.draw")
        handBtn.imageScaling = .scaleProportionallyDown
        handBtn.bezelStyle = .texturedSquare
        handBtn.isBordered = false
        handBtn.action = #selector(togglePassthroughAction)
        handBtn.target = self
        handBtn.tag = 0
        handBtn.toolTip = "Toggle Passthrough"
        toolbarView.addSubview(handBtn)
        bx += bsize + 6
        
        // Colors
        let colors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple, .white]
        for color in colors {
            let btn = NSButton(frame: NSRect(x: bx, y: by + 8, width: 16, height: 16))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 6
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor.black.cgColor
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.action = #selector(selectColor(_:))
            btn.target = self
            btn.toolTip = "Color"
            toolbarView.addSubview(btn)
            bx += 20
        }
        
        bx += 6
        
        // Undo
        let undoBtn = NSButton(frame: NSRect(x: bx, y: by, width: bsize, height: bsize))
        undoBtn.image = NSImage(named: "arrow.uturn.backward")
        undoBtn.imageScaling = .scaleProportionallyDown
        undoBtn.bezelStyle = .texturedSquare
        undoBtn.isBordered = false
        undoBtn.action = #selector(undoAction)
        undoBtn.target = self
        undoBtn.toolTip = "Undo (Cmd+Z)"
        toolbarView.addSubview(undoBtn)
        bx += bsize + 4
        
        // Clear
        let clearBtn = NSButton(frame: NSRect(x: bx, y: by, width: bsize, height: bsize))
        clearBtn.image = NSImage(named: "trash")
        clearBtn.imageScaling = .scaleProportionallyDown
        clearBtn.bezelStyle = .texturedSquare
        clearBtn.isBordered = false
        clearBtn.contentTintColor = .systemRed
        clearBtn.action = #selector(clearAction)
        clearBtn.target = self
        clearBtn.toolTip = "Clear All"
        toolbarView.addSubview(clearBtn)
        bx += bsize + 4
        
        // Close
        let closeBtn = NSButton(frame: NSRect(x: bx, y: by, width: bsize, height: bsize))
        closeBtn.image = NSImage(named: "xmark.circle.fill")
        closeBtn.imageScaling = .scaleProportionallyDown
        closeBtn.bezelStyle = .texturedSquare
        closeBtn.isBordered = false
        closeBtn.contentTintColor = .secondaryLabelColor
        closeBtn.action = #selector(closeAction)
        closeBtn.target = self
        closeBtn.toolTip = "Close"
        toolbarView.addSubview(closeBtn)
        
        // Help text at bottom
        let helpLabel = NSTextField(labelWithString: "ClearBoard | Cmd+Z=Undo | Cmd+Shift+Z=Redo | ESC=End")
        helpLabel.frame = NSRect(x: 20, y: 20, width: contentRect.width - 40, height: 16)
        helpLabel.textColor = NSColor.white.withAlphaComponent(0.5)
        helpLabel.alignment = .center
        helpLabel.font = NSFont.systemFont(ofSize: 11)
        containerView.addSubview(helpLabel)
        
        overlayWindow = window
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
