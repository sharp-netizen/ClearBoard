import SwiftUI
import Combine
import CoreGraphics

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
            canvasView.isHidden = isPassthrough
        }
        
        overlayWindow?.ignoresMouseEvents = isPassthrough
        
        if isPassthrough {
            overlayWindow?.level = .normal
            overlayWindow?.alphaValue = 0.05
            overlayWindow?.orderBack(nil)
        } else {
            overlayWindow?.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            overlayWindow?.alphaValue = 1.0
            overlayWindow?.orderFrontRegardless()
        }
    }
    
    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        guard let button = statusItem?.button else { return }
        
        button.image = NSImage(systemSymbolName: "scribble", accessibilityDescription: "ClearBoard")
        button.image?.size = NSSize(width: 18, height: 18)
        
        let menu = NSMenu()
        
        let showItem = NSMenuItem(title: "Show Overlay", action: #selector(toggleOverlay), keyEquivalent: "o")
        showItem.keyEquivalentModifierMask = [.command, .shift]
        showItem.target = self
        menu.addItem(showItem)
        
        let passthroughItem = NSMenuItem(title: "Toggle Passthrough", action: #selector(togglePassthroughMenu), keyEquivalent: "p")
        passthroughItem.keyEquivalentModifierMask = [.command, .shift]
        passthroughItem.target = self
        menu.addItem(passthroughItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let clearItem = NSMenuItem(title: "Clear Drawing", action: #selector(clearDrawing), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let quitItem = NSMenuItem(title: "Quit ClearBoard", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        
        statusItem?.menu = menu
    }
    
    @objc private func toggleOverlay() {
        toggle()
    }
    
    @objc private func togglePassthroughMenu() {
        if isActive {
            togglePassthrough()
        } else {
            activate()
            togglePassthrough()
        }
    }
    
    @objc private func clearDrawing() {
        DrawingManager.shared.clear()
    }
    
    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
    
    private func createOverlayWindow() {
        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main else {
            return
        }
        
        let contentRect = screen.frame
        
        let window = OverlayWindow(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenPrimary, .fullScreenAuxiliary]
        window.ignoresMouseEvents = false
        window.sharingType = .none
        
        let containerView = NSView(frame: contentRect)
        window.contentView = containerView
        
        let canvasView = DrawingCanvasViewWrapper(frame: contentRect)
        canvasView.isPassthroughMode = isPassthrough
        canvasView.isHidden = isPassthrough
        containerView.addSubview(canvasView)
        
        // === CLEAN TOOLBAR WITH LABELS ===
        let toolbarWidth: CGFloat = 280
        let toolbarHeight: CGFloat = 90
        let toolbarView = NSView(frame: NSRect(
            x: contentRect.width - toolbarWidth - 20,
            y: contentRect.height - toolbarHeight - 20,
            width: toolbarWidth,
            height: toolbarHeight
        ))
        toolbarView.wantsLayer = true
        toolbarView.layer?.backgroundColor = NSColor(white: 0.12, alpha: 0.95).cgColor
        toolbarView.layer?.cornerRadius = 12
        toolbarView.layer?.shadowColor = NSColor.black.cgColor
        toolbarView.layer?.shadowOpacity = 0.3
        toolbarView.layer?.shadowOffset = CGSize(width: 0, height: 4)
        toolbarView.layer?.shadowRadius = 8
        containerView.addSubview(toolbarView)
        
        // Title
        let titleLabel = NSTextField(labelWithString: "ClearBoard Toolbar")
        titleLabel.frame = NSRect(x: 16, y: toolbarHeight - 26, width: toolbarWidth - 32, height: 18)
        titleLabel.textColor = NSColor.white
        titleLabel.font = NSFont.boldSystemFont(ofSize: 13)
        toolbarView.addSubview(titleLabel)
        
        // Divider
        let divider = NSBox(frame: NSRect(x: 16, y: toolbarHeight - 30, width: toolbarWidth - 32, height: 1))
        divider.boxType = .separator
        divider.borderColor = NSColor.white.withAlphaComponent(0.15)
        toolbarView.addSubview(divider)
        
        // === ROW 1: Hand + Colors ===
        var bx: CGFloat = 16
        let row1y: CGFloat = 36
        
        // Hand button with label
        let handBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 32, height: 32))
        handBtn.image = NSImage(named: "hand.draw")
        handBtn.imageScaling = .scaleProportionallyDown
        handBtn.bezelStyle = .rounded
        handBtn.wantsLayer = true
        handBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.1).cgColor
        handBtn.layer?.cornerRadius = 6
        handBtn.action = #selector(togglePassthroughAction)
        handBtn.target = self
        handBtn.tag = 0
        handBtn.toolTip = "Hand: Toggle Passthrough mode"
        toolbarView.addSubview(handBtn)
        
        let handLabel = NSTextField(labelWithString: "Hand")
        handLabel.frame = NSRect(x: bx, y: row1y - 14, width: 32, height: 12)
        handLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        handLabel.alignment = .center
        handLabel.font = NSFont.systemFont(ofSize: 10)
        toolbarView.addSubview(handLabel)
        bx += 40
        
        // Color buttons with labels
        let colors: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple, .white]
        for color in colors {
            let btn = NSButton(frame: NSRect(x: bx, y: row1y + 4, width: 18, height: 18))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 7
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor.black.withAlphaComponent(0.3).cgColor
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.action = #selector(selectColor(_:))
            btn.target = self
            btn.toolTip = "Color"
            toolbarView.addSubview(btn)
            bx += 22
        }
        
        let colorLabel = NSTextField(labelWithString: "Colors")
        colorLabel.frame = NSRect(x: 56, y: row1y - 14, width: 90, height: 12)
        colorLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        colorLabel.alignment = .center
        colorLabel.font = NSFont.systemFont(ofSize: 10)
        toolbarView.addSubview(colorLabel)
        
        // === ROW 2: Undo + Clear + Close ===
        bx = toolbarWidth - 110
        
        // Undo button with label
        let undoBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 32, height: 32))
        undoBtn.image = NSImage(named: "arrow.uturn.backward")
        undoBtn.imageScaling = .scaleProportionallyDown
        undoBtn.bezelStyle = .rounded
        undoBtn.wantsLayer = true
        undoBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.1).cgColor
        undoBtn.layer?.cornerRadius = 6
        undoBtn.action = #selector(undoAction)
        undoBtn.target = self
        undoBtn.toolTip = "Undo (Cmd+Z)"
        toolbarView.addSubview(undoBtn)
        
        let undoLabel = NSTextField(labelWithString: "Undo")
        undoLabel.frame = NSRect(x: bx, y: row1y - 14, width: 32, height: 12)
        undoLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        undoLabel.alignment = .center
        undoLabel.font = NSFont.systemFont(ofSize: 10)
        toolbarView.addSubview(undoLabel)
        bx += 38
        
        // Clear button with label
        let clearBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 32, height: 32))
        clearBtn.image = NSImage(named: "trash")
        clearBtn.imageScaling = .scaleProportionallyDown
        clearBtn.bezelStyle = .rounded
        clearBtn.wantsLayer = true
        clearBtn.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.2).cgColor
        clearBtn.layer?.cornerRadius = 6
        clearBtn.contentTintColor = .systemRed
        clearBtn.action = #selector(clearAction)
        clearBtn.target = self
        clearBtn.toolTip = "Clear All"
        toolbarView.addSubview(clearBtn)
        
        let clearLabel = NSTextField(labelWithString: "Clear")
        clearLabel.frame = NSRect(x: bx, y: row1y - 14, width: 32, height: 12)
        clearLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        clearLabel.alignment = .center
        clearLabel.font = NSFont.systemFont(ofSize: 10)
        toolbarView.addSubview(clearLabel)
        bx += 38
        
        // Close button with label
        let closeBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 32, height: 32))
        closeBtn.image = NSImage(named: "xmark.circle.fill")
        closeBtn.imageScaling = .scaleProportionallyDown
        closeBtn.bezelStyle = .rounded
        closeBtn.wantsLayer = true
        closeBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.1).cgColor
        closeBtn.layer?.cornerRadius = 6
        closeBtn.contentTintColor = NSColor.white.withAlphaComponent(0.6)
        closeBtn.action = #selector(closeAction)
        closeBtn.target = self
        closeBtn.toolTip = "Close"
        toolbarView.addSubview(closeBtn)
        
        let closeLabel = NSTextField(labelWithString: "Close")
        closeLabel.frame = NSRect(x: bx, y: row1y - 14, width: 32, height: 12)
        closeLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        closeLabel.alignment = .center
        closeLabel.font = NSFont.systemFont(ofSize: 10)
        toolbarView.addSubview(closeLabel)
        
        // Help text
        let helpLabel = NSTextField(labelWithString: "Draw on screen | Cmd+Z = Undo | Cmd+Shift+Z = Redo | ESC = End")
        helpLabel.frame = NSRect(x: 20, y: 20, width: contentRect.width - 40, height: 16)
        helpLabel.textColor = NSColor.white.withAlphaComponent(0.4)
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
