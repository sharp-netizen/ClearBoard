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
        
        // === ELEGANT TOOLBAR ===
        let toolbarWidth: CGFloat = 340
        let toolbarHeight: CGFloat = 110
        let toolbarView = NSView(frame: NSRect(
            x: contentRect.width - toolbarWidth - 24,
            y: contentRect.height - toolbarHeight - 24,
            width: toolbarWidth,
            height: toolbarHeight
        ))
        toolbarView.wantsLayer = true
        // Modern dark gradient background
        toolbarView.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.95).cgColor
        toolbarView.layer?.cornerRadius = 20
        toolbarView.layer?.shadowColor = NSColor.black.cgColor
        toolbarView.layer?.shadowOpacity = 0.4
        toolbarView.layer?.shadowOffset = CGSize(width: 0, height: 8)
        toolbarView.layer?.shadowRadius = 20
        containerView.addSubview(toolbarView)
        
        // Title with accent
        let titleLabel = NSTextField(labelWithString: "ClearBoard")
        titleLabel.frame = NSRect(x: 20, y: toolbarHeight - 32, width: toolbarWidth - 40, height: 22)
        titleLabel.textColor = NSColor.white
        titleLabel.font = NSFont.systemFont(ofSize: 14, weight: .bold)
        toolbarView.addSubview(titleLabel)
        
        // Accent bar on left
        let accentBar = NSBox(frame: NSRect(x: 0, y: 0, width: 4, height: toolbarHeight))
        accentBar.boxType = .custom
        accentBar.fillColor = NSColor.systemBlue
        accentBar.borderColor = NSColor.clear
        toolbarView.addSubview(accentBar)
        
        // Subtle divider
        let divider = NSBox(frame: NSRect(x: 20, y: toolbarHeight - 36, width: toolbarWidth - 40, height: 1))
        divider.boxType = .separator
        divider.borderColor = NSColor.white.withAlphaComponent(0.08)
        toolbarView.addSubview(divider)
        
        // === ROW 1: Tools ===
        var bx: CGFloat = 36
        let row1y: CGFloat = 42
        
        // Hand/Passthrough button
        let handBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 40, height: 40))
        handBtn.image = NSImage(named: "hand.draw")
        handBtn.imageScaling = .scaleProportionallyDown
        handBtn.bezelStyle = .rounded
        handBtn.wantsLayer = true
        handBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        handBtn.layer?.cornerRadius = 10
        handBtn.action = #selector(togglePassthroughAction)
        handBtn.target = self
        handBtn.tag = 0
        handBtn.toolTip = "Toggle Passthrough mode"
        toolbarView.addSubview(handBtn)
        bx += 48
        
        // Color palette
        let colors: [NSColor] = [
            NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0),  // Red
            NSColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1.0),   // Orange
            NSColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1.0),   // Yellow
            NSColor(red: 0.2, green: 0.68, blue: 0.44, alpha: 1.0),  // Green
            NSColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0),   // Blue
            NSColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1.0), // Purple
            NSColor.white
        ]
        
        for color in colors {
            let btn = NSButton(frame: NSRect(x: bx, y: row1y + 8, width: 24, height: 24))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 12
            btn.layer?.borderWidth = 2
            btn.layer?.borderColor = NSColor.black.withAlphaComponent(0.15).cgColor
            btn.layer?.shadowColor = NSColor.black.cgColor
            btn.layer?.shadowOpacity = 0.25
            btn.layer?.shadowOffset = CGSize(width: 0, height: 2)
            btn.layer?.shadowRadius = 3
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.action = #selector(selectColor(_:))
            btn.target = self
            btn.toolTip = "Select color"
            toolbarView.addSubview(btn)
            bx += 30
        }
        
        // === ROW 2: Actions ===
        bx = toolbarWidth - 136
        
        // Undo button
        let undoBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 40, height: 40))
        undoBtn.image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Undo")
        undoBtn.imageScaling = .scaleProportionallyDown
        undoBtn.bezelStyle = .rounded
        undoBtn.wantsLayer = true
        undoBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        undoBtn.layer?.cornerRadius = 10
        undoBtn.action = #selector(undoAction)
        undoBtn.target = self
        undoBtn.toolTip = "Undo (Cmd+Z)"
        toolbarView.addSubview(undoBtn)
        bx += 48
        
        // Clear button
        let clearBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 40, height: 40))
        clearBtn.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Clear")
        clearBtn.imageScaling = .scaleProportionallyDown
        clearBtn.bezelStyle = .rounded
        clearBtn.wantsLayer = true
        clearBtn.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.15).cgColor
        clearBtn.layer?.cornerRadius = 10
        clearBtn.contentTintColor = NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)
        clearBtn.action = #selector(clearAction)
        clearBtn.target = self
        clearBtn.toolTip = "Clear All"
        toolbarView.addSubview(clearBtn)
        bx += 48
        
        // Close button
        let closeBtn = NSButton(frame: NSRect(x: bx, y: row1y, width: 40, height: 40))
        closeBtn.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")
        closeBtn.imageScaling = .scaleProportionallyDown
        closeBtn.bezelStyle = .rounded
        closeBtn.wantsLayer = true
        closeBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        closeBtn.layer?.cornerRadius = 10
        closeBtn.contentTintColor = NSColor.white.withAlphaComponent(0.6)
        closeBtn.action = #selector(closeAction)
        closeBtn.target = self
        closeBtn.toolTip = "Close Overlay"
        toolbarView.addSubview(closeBtn)
        
        // Help text at bottom
        let helpLabel = NSTextField(labelWithString: "Draw anywhere • Cmd+Z = Undo • Cmd+Shift+Z = Redo • ESC = End")
        helpLabel.frame = NSRect(x: 20, y: 8, width: contentRect.width - 40, height: 18)
        helpLabel.textColor = NSColor.white.withAlphaComponent(0.4)
        helpLabel.alignment = .center
        helpLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        containerView.addSubview(helpLabel)
        
        overlayWindow = window
    }
    
    @objc private func togglePassthroughAction(_ sender: NSButton) {
        sender.tag = sender.tag == 0 ? 1 : 0
        sender.image = NSImage(named: sender.tag == 0 ? "hand.draw" : "hand.point.up.left")
        
        // Animate button background
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            sender.layer?.backgroundColor = sender.tag == 0 
                ? NSColor.white.withAlphaComponent(0.08).cgColor
                : NSColor.systemGreen.withAlphaComponent(0.2).cgColor
        }
        
        togglePassthrough()
    }
    
    @objc private func selectColor(_ sender: NSButton) {
        let colors: [NSColor] = [
            NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0),
            NSColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1.0),
            NSColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1.0),
            NSColor(red: 0.2, green: 0.68, blue: 0.44, alpha: 1.0),
            NSColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0),
            NSColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1.0),
            NSColor.white
        ]
        if sender.tag >= 0 && sender.tag < colors.count {
            DrawingManager.shared.strokeSettings.color = colors[sender.tag].cgColor
            
            // Animate selection
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.1
                sender.layer?.borderWidth = 4
                sender.layer?.borderColor = NSColor.systemBlue.cgColor
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.completionHandler = {
                    sender.layer?.borderWidth = 2
                }
            }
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
