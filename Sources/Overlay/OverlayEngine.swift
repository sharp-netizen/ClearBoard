import SwiftUI
import Combine
import CoreGraphics
import ObjectiveC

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
        
        // === FEATURE-RICH TOOLBAR ===
        let toolbarWidth: CGFloat = 400
        let toolbarHeight: CGFloat = 120
        let toolbarView = NSView(frame: NSRect(
            x: contentRect.width - toolbarWidth - 20,
            y: contentRect.height - toolbarHeight - 20,
            width: toolbarWidth,
            height: toolbarHeight
        ))
        toolbarView.wantsLayer = true
        toolbarView.layer?.backgroundColor = NSColor(white: 0.12, alpha: 0.95).cgColor
        toolbarView.layer?.cornerRadius = 14
        toolbarView.layer?.shadowColor = NSColor.black.cgColor
        toolbarView.layer?.shadowOpacity = 0.35
        toolbarView.layer?.shadowOffset = CGSize(width: 0, height: 5)
        toolbarView.layer?.shadowRadius = 12
        containerView.addSubview(toolbarView)
        
        // Title
        let titleLabel = NSTextField(labelWithString: "ClearBoard")
        titleLabel.frame = NSRect(x: 20, y: toolbarHeight - 28, width: toolbarWidth - 40, height: 20)
        titleLabel.textColor = NSColor.white
        titleLabel.font = NSFont.boldSystemFont(ofSize: 14)
        toolbarView.addSubview(titleLabel)
        
        // Divider
        let divider = NSBox(frame: NSRect(x: 20, y: toolbarHeight - 32, width: toolbarWidth - 40, height: 1))
        divider.boxType = .separator
        divider.borderColor = NSColor.white.withAlphaComponent(0.15)
        toolbarView.addSubview(divider)
        
        // === ROW 1: Tool Selector (Pen, Highlighter, Marker, Eraser, Arrow, Rectangle, Circle) ===
        let toolLabel = NSTextField(labelWithString: "Tool:")
        toolLabel.frame = NSRect(x: 20, y: 78, width: 50, height: 16)
        toolLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        toolLabel.font = NSFont.systemFont(ofSize: 11)
        toolbarView.addSubview(toolLabel)
        
        let tools: [(String, String, ToolType)] = [
            ("pencil", "Pen", .pen),
            ("highlighter", "Highlight", .highlighter),
            ("pencil.tip", "Marker", .marker),
            ("eraser", "Eraser", .eraser),
            ("arrow.right", "Arrow", .arrow),
            ("rectangle", "Rect", .rectangle),
            ("circle", "Circle", .circle)
        ]
        
        var tx: CGFloat = 60
        let toolSize: CGFloat = 28
        
        for (icon, name, toolType) in tools {
            let btn = NSButton(frame: NSRect(x: tx, y: 75, width: toolSize, height: toolSize))
            btn.image = NSImage(systemSymbolName: icon, accessibilityDescription: name)
            btn.imageScaling = .scaleProportionallyDown
            btn.bezelStyle = .rounded
            btn.wantsLayer = true
            btn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
            btn.layer?.cornerRadius = 6
            btn.tag = tools.firstIndex(where: { $0.2 == toolType }) ?? 0
            btn.action = #selector(selectTool(_:))
            btn.target = self
            btn.toolTip = name
            toolbarView.addSubview(btn)
            
            // Tool name below button
            let nameLbl = NSTextField(labelWithString: name)
            nameLbl.frame = NSRect(x: tx - 4, y: 58, width: toolSize + 8, height: 14)
            nameLbl.textColor = NSColor.white.withAlphaComponent(0.5)
            nameLbl.alignment = .center
            nameLbl.font = NSFont.systemFont(ofSize: 9)
            toolbarView.addSubview(nameLbl)
            
            tx += 36
        }
        
        tx = 270
        
        // Passthrough toggle
        let passBtn = NSButton(frame: NSRect(x: tx, y: 75, width: toolSize, height: toolSize))
        passBtn.image = NSImage(systemSymbolName: "hand.draw", accessibilityDescription: "Passthrough")
        passBtn.imageScaling = .scaleProportionallyDown
        passBtn.bezelStyle = .rounded
        passBtn.wantsLayer = true
        passBtn.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.2).cgColor
        passBtn.layer?.cornerRadius = 6
        passBtn.tag = 0
        passBtn.action = #selector(togglePassthroughAction)
        passBtn.target = self
        passBtn.toolTip = "Passthrough"
        toolbarView.addSubview(passBtn)
        
        let passLbl = NSTextField(labelWithString: "Pass")
        passLbl.frame = NSRect(x: tx - 2, y: 58, width: toolSize + 4, height: 14)
        passLbl.textColor = NSColor.systemOrange.withAlphaComponent(0.8)
        passLbl.alignment = .center
        passLbl.font = NSFont.systemFont(ofSize: 9)
        toolbarView.addSubview(passLbl)
        
        tx += 36
        
        // Undo/Redo
        let undoBtn = NSButton(frame: NSRect(x: tx, y: 75, width: toolSize, height: toolSize))
        undoBtn.image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Undo")
        undoBtn.imageScaling = .scaleProportionallyDown
        undoBtn.bezelStyle = .rounded
        undoBtn.wantsLayer = true
        undoBtn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        undoBtn.layer?.cornerRadius = 6
        undoBtn.action = #selector(undoAction)
        undoBtn.target = self
        undoBtn.toolTip = "Undo (Cmd+Z)"
        toolbarView.addSubview(undoBtn)
        
        let undoLbl = NSTextField(labelWithString: "Undo")
        undoLbl.frame = NSRect(x: tx - 2, y: 58, width: toolSize + 4, height: 14)
        undoLbl.textColor = NSColor.white.withAlphaComponent(0.5)
        undoLbl.alignment = .center
        undoLbl.font = NSFont.systemFont(ofSize: 9)
        toolbarView.addSubview(undoLbl)
        tx += 36
        
        // Clear
        let clearBtn = NSButton(frame: NSRect(x: tx, y: 75, width: toolSize, height: toolSize))
        clearBtn.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Clear")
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
        
        let clearLbl = NSTextField(labelWithString: "Clear")
        clearLbl.frame = NSRect(x: tx - 2, y: 58, width: toolSize + 4, height: 14)
        clearLbl.textColor = NSColor.systemRed.withAlphaComponent(0.8)
        clearLbl.alignment = .center
        clearLbl.font = NSFont.systemFont(ofSize: 9)
        toolbarView.addSubview(clearLbl)
        
        // === ROW 2: Colors + Size Slider ===
        
        // Colors section
        let colorLabel = NSTextField(labelWithString: "Color:")
        colorLabel.frame = NSRect(x: 20, y: 38, width: 50, height: 16)
        colorLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        colorLabel.font = NSFont.systemFont(ofSize: 11)
        toolbarView.addSubview(colorLabel)
        
        let colors: [NSColor] = [
            NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0),   // Red
            NSColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1.0),    // Orange
            NSColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1.0),    // Yellow
            NSColor(red: 0.2, green: 0.68, blue: 0.44, alpha: 1.0),    // Green
            NSColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0),     // Blue
            NSColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1.0),   // Purple
            NSColor.white
        ]
        
        var cx: CGFloat = 70
        for color in colors {
            let btn = NSButton(frame: NSRect(x: cx, y: 40, width: 20, height: 20))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 8
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor.black.withAlphaComponent(0.3).cgColor
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.action = #selector(selectColor(_:))
            btn.target = self
            btn.toolTip = "Color"
            toolbarView.addSubview(btn)
            cx += 26
        }
        
        // Size slider
        let sizeLabel = NSTextField(labelWithString: "Size:")
        sizeLabel.frame = NSRect(x: 240, y: 38, width: 40, height: 16)
        sizeLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        sizeLabel.font = NSFont.systemFont(ofSize: 11)
        toolbarView.addSubview(sizeLabel)
        
        let sizeSlider = NSSlider(frame: NSRect(x: 280, y: 40, width: 100, height: 20))
        sizeSlider.minValue = 1
        sizeSlider.maxValue = 20
        sizeSlider.integerValue = Int(DrawingManager.shared.strokeSettings.width)
        sizeSlider.target = self
        sizeSlider.action = #selector(changeSize(_:))
        sizeSlider.wantsLayer = true
        toolbarView.addSubview(sizeSlider)
        
        // Size value display
        let sizeValue = NSTextField(labelWithString: "\(Int(DrawingManager.shared.strokeSettings.width))")
        sizeValue.frame = NSRect(x: 385, y: 38, width: 30, height: 16)
        sizeValue.textColor = NSColor.white
        sizeValue.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        toolbarView.addSubview(sizeValue)
        
        // Store slider reference for size updates (use associated object instead)
        objc_setAssociatedObject(toolbarView, "sliderTag", 998, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        
        // Help text
        let helpLabel = NSTextField(labelWithString: "Draw anywhere | Cmd+Z = Undo | Cmd+Shift+Z = Redo | ESC = End")
        helpLabel.frame = NSRect(x: 20, y: 8, width: contentRect.width - 40, height: 16)
        helpLabel.textColor = NSColor.white.withAlphaComponent(0.4)
        helpLabel.alignment = .center
        helpLabel.font = NSFont.systemFont(ofSize: 11)
        containerView.addSubview(helpLabel)
        
        overlayWindow = window
    }
    
    @objc private func togglePassthroughAction(_ sender: NSButton) {
        sender.tag = sender.tag == 0 ? 1 : 0
        sender.image = NSImage(systemSymbolName: sender.tag == 0 ? "hand.draw" : "hand.point.up.left", accessibilityDescription: sender.tag == 0 ? "Passthrough" : "Drawing")
        sender.layer?.backgroundColor = sender.tag == 0 
            ? NSColor.systemOrange.withAlphaComponent(0.2).cgColor
            : NSColor.systemGreen.withAlphaComponent(0.2).cgColor
        togglePassthrough()
    }
    
    @objc private func selectTool(_ sender: NSButton) {
        let tools: [ToolType] = [.pen, .highlighter, .marker, .eraser, .arrow, .rectangle, .circle]
        if sender.tag >= 0 && sender.tag < tools.count {
            DrawingManager.shared.currentTool = tools[sender.tag]
            
            // Highlight selected tool
            for subview in sender.superview?.subviews ?? [] {
                if let btn = subview as? NSButton, btn.tag >= 0 && btn.tag < 7 {
                    btn.layer?.backgroundColor = btn.tag == sender.tag
                        ? NSColor.systemBlue.withAlphaComponent(0.3).cgColor
                        : NSColor.white.withAlphaComponent(0.08).cgColor
                }
            }
        }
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
        }
    }
    
    @objc private func changeSize(_ sender: NSSlider) {
        DrawingManager.shared.strokeSettings.width = CGFloat(sender.integerValue)
        
        // Update size value label
        if let toolbarView = overlayWindow?.contentView?.subviews.first(where: { $0 is NSView && $0.frame.width == 400 }) {
            for subview in toolbarView.subviews {
                if let lbl = subview as? NSTextField, lbl.stringValue == "\(Int(DrawingManager.shared.strokeSettings.width))" || lbl.stringValue == "\(sender.integerValue)" {
                    lbl.stringValue = "\(sender.integerValue)"
                    break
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
