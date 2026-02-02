import SwiftUI
import Combine
import CoreGraphics
import ObjectiveC

// MARK: - Overlay Window
final class OverlayWindow: NSWindow {
    var toolbarRect: NSRect?
    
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
    private var hudWindow: NSWindow?
    private var statusItem: NSStatusItem?
    
    // Toolbar dimensions
    private let toolbarWidth: CGFloat = 64
    private let toolbarHeight: CGFloat = 700
    private var toolbarFrame: NSRect = .zero
    
    private override init() {
        super.init()
        setupStatusBar()
    }
    
    func activate() {
        guard !isActive else { return }
        calculateToolbarFrame()
        createOverlayWindow()
        createRightSideHUD()
        
        // Set initial window levels
        overlayWindow?.level = .normal
        overlayWindow?.orderFrontRegardless()
        hudWindow?.level = .screenSaver
        hudWindow?.orderFrontRegardless()
        
        isActive = true
    }
    
    func deactivate() {
        hudWindow?.orderOut(nil)
        hudWindow = nil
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
        
        // Only the drawing overlay ignores mouse events when passthrough is ON
        overlayWindow?.ignoresMouseEvents = isPassthrough
        // Toolbar ALWAYS receives clicks
        hudWindow?.ignoresMouseEvents = false
        
        if isPassthrough {
            // Drawing overlay lowered so clicks pass through to apps below
            overlayWindow?.level = .normal
            overlayWindow?.orderBack(nil)
            // Toolbar stays on top
            hudWindow?.level = .screenSaver
            hudWindow?.orderFrontRegardless()
        } else {
            // Drawing overlay on top for drawing (but below toolbar)
            overlayWindow?.level = .normal
            // Toolbar on top of everything
            hudWindow?.level = .screenSaver
            hudWindow?.orderFrontRegardless()
        }
        
        // Update passthrough button appearance
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if let hudView = self.hudWindow?.contentView?.subviews.first(where: { $0 is NSVisualEffectView }),
               let passBtn = objc_getAssociatedObject(hudView, "passthroughButton") as? NSButton {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                passBtn.tag = self.isPassthrough ? 1 : 0
                passBtn.image = NSImage(systemSymbolName: self.isPassthrough ? "hand.point.up.left" : "hand.draw", accessibilityDescription: self.isPassthrough ? "Drawing" : "Passthrough")
                passBtn.layer?.backgroundColor = self.isPassthrough 
                    ? NSColor.systemGreen.withAlphaComponent(0.15).cgColor
                    : NSColor.systemOrange.withAlphaComponent(0.15).cgColor
                CATransaction.commit()
            }
        }
    }
    
    private func calculateToolbarFrame() {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        
        toolbarFrame = NSRect(
            x: screenFrame.maxX - toolbarWidth - 20,
            y: screenFrame.midY - toolbarHeight / 2,
            width: toolbarWidth,
            height: toolbarHeight
        )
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
        
        let passthroughItem = NSMenuItem(title: "Toggle Passthrough (Cmd+Shift+P)", action: #selector(togglePassthroughMenu), keyEquivalent: "p")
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
    
    // Close toolbar and enable passthrough mode
    @objc private func closeToolbarAction(_ sender: NSButton) {
        // Hide toolbar
        hudWindow?.orderOut(nil)
        // Enable passthrough so clicks go through to apps below
        if !isPassthrough {
            togglePassthrough()
        }
    }
    
    // MARK: - Right Side HUD
    private func createRightSideHUD() {
        hudWindow = NSWindow(contentRect: toolbarFrame, styleMask: [.borderless], backing: .buffered, defer: false)
        guard let hud = hudWindow else { return }
        
        hud.isOpaque = false
        hud.backgroundColor = .clear
        hud.hasShadow = true
        hud.level = .screenSaver
        hud.ignoresMouseEvents = isPassthrough
        
        let hudContainer = NSView(frame: toolbarFrame)
        hudContainer.wantsLayer = true
        
        // Glassmorphism effect
        let vibrancyView = NSVisualEffectView(frame: hudContainer.bounds)
        vibrancyView.material = .hudWindow
        vibrancyView.blendingMode = .behindWindow
        vibrancyView.wantsLayer = true
        vibrancyView.layer?.cornerRadius = 32
        vibrancyView.layer?.masksToBounds = true
        vibrancyView.layer?.borderWidth = 1
        vibrancyView.layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor
        vibrancyView.layer?.shadowColor = NSColor.black.cgColor
        vibrancyView.layer?.shadowOpacity = 0.15
        vibrancyView.layer?.shadowOffset = CGSize(width: 0, height: 4)
        vibrancyView.layer?.shadowRadius = 8
        
        hudContainer.addSubview(vibrancyView)
        hud.contentView = hudContainer
        
        var by: CGFloat = 12
        let buttonSize: CGFloat = 36
        let buttonSpacing: CGFloat = 8
        
        // === CLOSE BUTTON (X) ===
        let closeBtn = createCapsuleButton(
            icon: "xmark",
            frame: NSRect(x: (toolbarWidth - buttonSize) / 2, y: by, width: buttonSize, height: buttonSize),
            tag: 0,
            action: #selector(closeToolbarAction(_:)),
            target: self
        )
        closeBtn.toolTip = "Close & Enable Passthrough"
        closeBtn.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.15).cgColor
        closeBtn.contentTintColor = .systemRed
        vibrancyView.addSubview(closeBtn)
        by += buttonSize + buttonSpacing + 8
        
        // Divider
        let divider0 = createDivider(frame: NSRect(x: 16, y: by, width: toolbarWidth - 32, height: 1))
        vibrancyView.addSubview(divider0)
        by += 16
        
        // === TOOLS SECTION ===
        let tools: [(String, ToolType)] = [
            ("pencil", .pen),
            ("highlighter", .highlighter),
            ("eraser", .eraser),
            ("arrow.right", .arrow),
            ("rectangle", .rectangle),
            ("circle", .circle)
        ]
        
        for (icon, toolType) in tools {
            let btn = createCapsuleButton(
                icon: icon,
                frame: NSRect(x: (toolbarWidth - buttonSize) / 2, y: by, width: buttonSize, height: buttonSize),
                tag: tools.firstIndex(where: { $0.1 == toolType }) ?? 0,
                action: #selector(selectTool(_:)),
                target: self
            )
            btn.toolTip = "\(icon.capitalized)"
            vibrancyView.addSubview(btn)
            by += buttonSize + buttonSpacing
        }
        
        // Divider
        by += 8
        let divider1 = createDivider(frame: NSRect(x: 16, y: by, width: toolbarWidth - 32, height: 1))
        vibrancyView.addSubview(divider1)
        by += 16
        
        // === PASSTHROUGH TOGGLE ===
        let passBtn = createCapsuleButton(
            icon: "hand.draw",
            frame: NSRect(x: (toolbarWidth - buttonSize) / 2, y: by, width: buttonSize, height: buttonSize),
            tag: 0,
            action: #selector(togglePassthroughAction(_:)),
            target: self
        )
        passBtn.toolTip = "Passthrough"
        passBtn.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.15).cgColor
        vibrancyView.addSubview(passBtn)
        objc_setAssociatedObject(vibrancyView, "passthroughButton", passBtn, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        by += buttonSize + buttonSpacing + 8
        
        // Divider
        let divider2 = createDivider(frame: NSRect(x: 16, y: by, width: toolbarWidth - 32, height: 1))
        vibrancyView.addSubview(divider2)
        by += 16
        
        // === COLORS (3 colors - Red, Black, White - Vertical) ===
        let colorButtons: [(NSColor, Int)] = [
            (NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0), 0),  // Red
            (NSColor.black, 1),  // Black
            (NSColor.white, 2)   // White
        ]
        
        // Create a container for color buttons (vertical)
        let colorContainer = NSView(frame: NSRect(x: 6, y: by, width: toolbarWidth - 12, height: 120))
        colorContainer.wantsLayer = true
        
        let colorButtonSize: CGFloat = 36
        let colorSpacing: CGFloat = 12  // Vertical spacing between colors
        
        for (color, tag) in colorButtons {
            let colorBtn = NSButton(frame: NSRect(
                x: (toolbarWidth - 12 - colorButtonSize) / 2,
                y: CGFloat(2 - tag) * (colorButtonSize + colorSpacing),
                width: colorButtonSize,
                height: colorButtonSize
            ))
            colorBtn.wantsLayer = true
            colorBtn.layer?.backgroundColor = color.cgColor
            colorBtn.layer?.cornerRadius = colorButtonSize / 2
            colorBtn.layer?.borderWidth = 0
            colorBtn.title = ""  // Remove any text
            colorBtn.attributedTitle = NSAttributedString(string: "")
            colorBtn.isBordered = false
            colorBtn.tag = tag
            colorBtn.action = #selector(selectSimpleColor(_:))
            colorBtn.target = self
            
            // Check if this color is currently selected
            let currentColor = DrawingManager.shared.strokeSettings.color
            let isSelected = isColorEqual(color, currentColor)
            
            if isSelected {
                // Light blue ring for selected (like WiFi icon)
                colorBtn.layer?.borderWidth = 3
                colorBtn.layer?.borderColor = NSColor.systemBlue.cgColor
            }
            
            colorContainer.addSubview(colorBtn)
        }
        
        vibrancyView.addSubview(colorContainer)
        by += 120 + buttonSpacing
        
        // Divider
        by += 8
        let divider3 = createDivider(frame: NSRect(x: 16, y: by, width: toolbarWidth - 32, height: 1))
        vibrancyView.addSubview(divider3)
        by += 16
        
        // === ACTIONS SECTION ===
        let undoBtn = createCapsuleButton(
            icon: "arrow.uturn.backward",
            frame: NSRect(x: (toolbarWidth - buttonSize) / 2, y: by, width: buttonSize, height: buttonSize),
            tag: 0,
            action: #selector(undoAction),
            target: self
        )
        undoBtn.toolTip = "Undo"
        vibrancyView.addSubview(undoBtn)
        by += buttonSize + buttonSpacing
        
        // Clear Drawing button with label
        let clearContainer = NSView(frame: NSRect(x: (toolbarWidth - 48) / 2, y: by, width: 48, height: 48))
        clearContainer.wantsLayer = true
        
        let clearBtn = createCapsuleButton(
            icon: "trash.fill",
            frame: NSRect(x: 6, y: 6, width: 36, height: 36),
            tag: 0,
            action: #selector(clearAction),
            target: self
        )
        clearBtn.toolTip = "Clear Drawing"
        clearBtn.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.2).cgColor
        clearBtn.contentTintColor = .systemRed
        
        clearContainer.addSubview(clearBtn)
        vibrancyView.addSubview(clearContainer)
        
        hudWindow = hud
    }
    
    private func createCapsuleButton(icon: String, frame: NSRect, tag: Int, action: Selector, target: AnyObject) -> NSButton {
        let btn = NSButton(frame: frame)
        btn.image = NSImage(systemSymbolName: icon, accessibilityDescription: icon.capitalized)
        btn.imageScaling = .scaleProportionallyDown
        btn.bezelStyle = .rounded
        btn.wantsLayer = true
        btn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.1).cgColor
        btn.layer?.cornerRadius = 10
        btn.layer?.borderWidth = 1
        btn.layer?.borderColor = NSColor.white.withAlphaComponent(0.15).cgColor
        btn.contentTintColor = NSColor.labelColor
        btn.tag = tag
        btn.action = action
        btn.target = target
        return btn
    }
    
    private func createColorSwatch(color: NSColor, name: String, alpha: CGFloat, frame: NSRect, tag: Int, action: Selector, target: AnyObject) -> NSButton {
        let btn = NSButton(frame: frame)
        btn.wantsLayer = true
        
        // Create gradient background for color swatch
        let gradientLayer = CAGradientLayer()
        gradientLayer.frame = btn.bounds
        gradientLayer.cornerRadius = 8
        gradientLayer.colors = [color.cgColor, color.withAlphaComponent(alpha * 0.8).cgColor]
        btn.layer?.addSublayer(gradientLayer)
        
        // White border
        btn.layer?.cornerRadius = 8
        btn.layer?.borderWidth = 2
        btn.layer?.borderColor = NSColor.white.withAlphaComponent(0.3).cgColor
        
        // Tag and action
        btn.tag = tag
        btn.action = action
        btn.target = target
        
        return btn
    }
    
    private func createDivider(frame: NSRect) -> NSBox {
        let divider = NSBox(frame: frame)
        divider.boxType = .custom
        divider.fillColor = NSColor.white.withAlphaComponent(0.15)
        divider.borderColor = .clear
        return divider
    }
    
    // Helper to compare CGColors
    private func isColorEqual(_ nsColor: NSColor, _ cgColor: CGColor) -> Bool {
        let targetColor = NSColor(cgColor: cgColor)
        return nsColor.isEqual(targetColor)
    }
    
    // Select simple 3-color
    @objc private func selectSimpleColor(_ sender: NSButton) {
        let colors: [NSColor] = [
            NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0),  // Red
            NSColor.black,  // Black
            NSColor.white   // White
        ]
        
        if sender.tag >= 0 && sender.tag < colors.count {
            DrawingManager.shared.strokeSettings.color = colors[sender.tag].cgColor
            
            // Update all color buttons on next runloop to avoid layout recursion
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.updateColorButtonSelection(selectedTag: sender.tag)
            }
        }
    }
    
    private func updateColorButtonSelection(selectedTag: Int) {
        guard let colorContainer = hudWindow?.contentView?.subviews.first(where: { $0 is NSVisualEffectView })?.subviews.first(where: { $0 is NSView && $0.frame.width == self.toolbarWidth - 12 }) else {
            return
        }
        
        for subview in colorContainer.subviews {
            if let btn = subview as? NSButton {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                btn.layer?.borderWidth = btn.tag == selectedTag ? 3 : 0
                btn.layer?.borderColor = btn.tag == selectedTag ? NSColor.systemBlue.cgColor : nil
                CATransaction.commit()
            }
        }
    }
    
    @objc private func togglePassthroughAction(_ sender: NSButton) {
        sender.tag = sender.tag == 0 ? 1 : 0
        sender.image = NSImage(systemSymbolName: sender.tag == 0 ? "hand.draw" : "hand.point.up.left", accessibilityDescription: sender.tag == 0 ? "Passthrough" : "Drawing")
        
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sender.layer?.backgroundColor = sender.tag == 0 
            ? NSColor.systemOrange.withAlphaComponent(0.15).cgColor
            : NSColor.systemGreen.withAlphaComponent(0.15).cgColor
        CATransaction.commit()
        
        togglePassthrough()
    }
    
    @objc private func selectTool(_ sender: NSButton) {
        let tools: [ToolType] = [.pen, .highlighter, .eraser, .arrow, .rectangle, .circle]
        if sender.tag >= 0 && sender.tag < tools.count {
            DrawingManager.shared.currentTool = tools[sender.tag]
            
            // Update tool selection on next runloop
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.updateToolSelection(selectedTag: sender.tag)
            }
        }
    }
    
    private func updateToolSelection(selectedTag: Int) {
        guard let hudView = hudWindow?.contentView?.subviews.first(where: { $0 is NSVisualEffectView }) else { return }
        
        for subview in hudView.subviews {
            if let btn = subview as? NSButton, btn.tag >= 0 && btn.tag < 6 {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                btn.layer?.backgroundColor = btn.tag == selectedTag
                    ? NSColor.systemBlue.withAlphaComponent(0.25).cgColor
                    : NSColor.white.withAlphaComponent(0.1).cgColor
                CATransaction.commit()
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
    
    @objc private func undoAction() {
        DrawingManager.shared.undo()
    }
    
    @objc private func clearAction() {
        DrawingManager.shared.clear()
    }
    
    // MARK: - Overlay Window (Drawing Canvas) - Full Screen
    private func createOverlayWindow() {
        guard let screen = NSScreen.main else { return }
        let contentRect = screen.frame
        
        let window = OverlayWindow(contentRect: contentRect, styleMask: [.borderless], backing: .buffered, defer: false)
        
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.ignoresMouseEvents = isPassthrough
        
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenPrimary, .fullScreenAuxiliary]
        window.sharingType = .none
        
        let canvasView = DrawingCanvasViewWrapper(frame: contentRect)
        canvasView.isPassthroughMode = isPassthrough
        canvasView.isHidden = isPassthrough
        canvasView.toolbarRect = toolbarFrame  // Pass toolbar rect to ignore clicks there
        window.contentView = canvasView
        
        overlayWindow = window
    }
}
#endif
