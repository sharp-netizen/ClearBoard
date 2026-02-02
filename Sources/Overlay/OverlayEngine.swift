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
            overlayWindow?.alphaValue = 0.03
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
        
        // === GLASSMORPHISM FLOATING HUD ===
        // Position at BOTTOM of screen for maximum drawing area
        let hudWidth: CGFloat = 520
        let hudHeight: CGFloat = 64
        
        // Main HUD container with rounded capsule shape
        let hudContainer = NSView(frame: NSRect(
            x: (contentRect.width - hudWidth) / 2,
            y: 30,
            width: hudWidth,
            height: hudHeight
        ))
        hudContainer.wantsLayer = true
        
        // Glassmorphism effect using NSVisualEffectView
        let vibrancyView = NSVisualEffectView(frame: hudContainer.bounds)
        vibrancyView.material = .hudWindow
        vibrancyView.blendingMode = .behindWindow
        vibrancyView.wantsLayer = true
        vibrancyView.layer?.cornerRadius = hudHeight / 2
        vibrancyView.layer?.masksToBounds = true
        
        // Thin border for definition
        vibrancyView.layer?.borderWidth = 1
        vibrancyView.layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor
        
        // Subtle shadow for floating effect
        vibrancyView.layer?.shadowColor = NSColor.black.cgColor
        vibrancyView.layer?.shadowOpacity = 0.15
        vibrancyView.layer?.shadowOffset = CGSize(width: 0, height: 4)
        vibrancyView.layer?.shadowRadius = 8
        
        hudContainer.addSubview(vibrancyView)
        containerView.addSubview(hudContainer)
        
        // === SF SYMBOLS ONLY - NO LABELS ===
        
        // Spacing constants
        let buttonSize: CGFloat = 36
        let buttonSpacing: CGFloat = 8
        let sectionSpacing: CGFloat = 16
        
        var bx: CGFloat = 20
        
        // === TOOLS SECTION ===
        let tools: [(String, ToolType)] = [
            ("pencil", .pen),
            ("highlighter", .highlighter),
            ("pencil.tip", .marker),
            ("eraser", .eraser),
            ("arrow.right", .arrow),
            ("rectangle", .rectangle),
            ("circle", .circle)
        ]
        
        for (icon, toolType) in tools {
            let btn = createCapsuleButton(
                icon: icon,
                frame: NSRect(x: bx, y: (hudHeight - buttonSize) / 2, width: buttonSize, height: buttonSize),
                tag: tools.firstIndex(where: { $0.1 == toolType }) ?? 0,
                action: #selector(selectTool(_:)),
                target: self
            )
            btn.toolTip = "\(icon.capitalized)"
            vibrancyView.addSubview(btn)
            bx += buttonSize + buttonSpacing
        }
        
        // Divider line
        bx += sectionSpacing / 2
        let divider1 = createDivider(frame: NSRect(x: bx, y: 12, width: 1, height: hudHeight - 24))
        vibrancyView.addSubview(divider1)
        bx += sectionSpacing / 2 + 8
        
        // === PASSTHROUGH TOGGLE ===
        let passBtn = createCapsuleButton(
            icon: "hand.draw",
            frame: NSRect(x: bx, y: (hudHeight - buttonSize) / 2, width: buttonSize, height: buttonSize),
            tag: 0,
            action: #selector(togglePassthroughAction(_:)),
            target: self
        )
        passBtn.toolTip = "Passthrough"
        passBtn.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.15).cgColor
        vibrancyView.addSubview(passBtn)
        bx += buttonSize + buttonSpacing + sectionSpacing
        
        // Divider
        let divider2 = createDivider(frame: NSRect(x: bx, y: 12, width: 1, height: hudHeight - 24))
        vibrancyView.addSubview(divider2)
        bx += sectionSpacing / 2 + 8
        
        // === COLORS SECTION ===
        let colors: [(NSColor, String)] = [
            (NSColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0), "red"),
            (NSColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1.0), "orange"),
            (NSColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1.0), "yellow"),
            (NSColor(red: 0.2, green: 0.68, blue: 0.44, alpha: 1.0), "green"),
            (NSColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0), "blue"),
            (NSColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1.0), "purple"),
            (NSColor.white, "white")
        ]
        
        for (color, _) in colors {
            let btn = createColorButton(
                color: color,
                frame: NSRect(x: bx, y: (hudHeight - buttonSize) / 2, width: buttonSize, height: buttonSize),
                tag: colors.firstIndex(where: { $0.0 == color }) ?? 0,
                action: #selector(selectColor(_:)),
                target: self
            )
            btn.toolTip = "Color"
            vibrancyView.addSubview(btn)
            bx += buttonSize + buttonSpacing
        }
        
        // Divider
        bx += sectionSpacing / 2
        let divider3 = createDivider(frame: NSRect(x: bx, y: 12, width: 1, height: hudHeight - 24))
        vibrancyView.addSubview(divider3)
        bx += sectionSpacing / 2 + 8
        
        // === SIZE SLIDER ===
        let sizeLabel = NSTextField(labelWithString: "Size")
        sizeLabel.frame = NSRect(x: bx, y: (hudHeight - 14) / 2, width: 35, height: 14)
        sizeLabel.textColor = NSColor.labelColor.withAlphaComponent(0.6)
        sizeLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        vibrancyView.addSubview(sizeLabel)
        bx += 40
        
        let sizeSlider = NSSlider(frame: NSRect(x: bx, y: (hudHeight - 20) / 2, width: 80, height: 20))
        sizeSlider.minValue = 1
        sizeSlider.maxValue = 20
        sizeSlider.integerValue = Int(DrawingManager.shared.strokeSettings.width)
        sizeSlider.target = self
        sizeSlider.action = #selector(changeSize(_:))
        sizeSlider.wantsLayer = true
        sizeSlider.layer?.cornerRadius = 4
        vibrancyView.addSubview(sizeSlider)
        bx += 90
        
        // Size value
        let sizeValue = NSTextField(labelWithString: "\(Int(DrawingManager.shared.strokeSettings.width))")
        sizeValue.frame = NSRect(x: bx, y: (hudHeight - 14) / 2, width: 22, height: 14)
        sizeValue.textColor = NSColor.labelColor
        sizeValue.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        vibrancyView.addSubview(sizeValue)
        bx += 28
        
        // Divider
        bx += sectionSpacing / 2
        let divider4 = createDivider(frame: NSRect(x: bx, y: 12, width: 1, height: hudHeight - 24))
        vibrancyView.addSubview(divider4)
        bx += sectionSpacing / 2 + 8
        
        // === ACTIONS SECTION ===
        let undoBtn = createCapsuleButton(
            icon: "arrow.uturn.backward",
            frame: NSRect(x: bx, y: (hudHeight - buttonSize) / 2, width: buttonSize, height: buttonSize),
            tag: 0,
            action: #selector(undoAction),
            target: self
        )
        undoBtn.toolTip = "Undo"
        vibrancyView.addSubview(undoBtn)
        bx += buttonSize + buttonSpacing
        
        let clearBtn = createCapsuleButton(
            icon: "trash",
            frame: NSRect(x: bx, y: (hudHeight - buttonSize) / 2, width: buttonSize, height: buttonSize),
            tag: 0,
            action: #selector(clearAction),
            target: self
        )
        clearBtn.toolTip = "Clear"
        clearBtn.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.15).cgColor
        clearBtn.contentTintColor = .systemRed
        vibrancyView.addSubview(clearBtn)
        
        // Store references for updates
        objc_setAssociatedObject(vibrancyView, "sizeSlider", sizeSlider, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        objc_setAssociatedObject(vibrancyView, "sizeValue", sizeValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        objc_setAssociatedObject(vibrancyView, "passthroughButton", passBtn, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        
        overlayWindow = window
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
    
    private func createColorButton(color: NSColor, frame: NSRect, tag: Int, action: Selector, target: AnyObject) -> NSButton {
        let btn = NSButton(frame: frame)
        btn.wantsLayer = true
        btn.layer?.backgroundColor = color.cgColor
        btn.layer?.cornerRadius = 10
        btn.layer?.borderWidth = 1.5
        btn.layer?.borderColor = NSColor.black.withAlphaComponent(0.15).cgColor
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
    
    @objc private func togglePassthroughAction(_ sender: NSButton) {
        sender.tag = sender.tag == 0 ? 1 : 0
        sender.image = NSImage(systemSymbolName: sender.tag == 0 ? "hand.draw" : "hand.point.up.left", accessibilityDescription: sender.tag == 0 ? "Passthrough" : "Drawing")
        
        // Visual feedback
        sender.layer?.backgroundColor = sender.tag == 0 
            ? NSColor.systemOrange.withAlphaComponent(0.15).cgColor
            : NSColor.systemGreen.withAlphaComponent(0.15).cgColor
        
        togglePassthrough()
    }
    
    @objc private func selectTool(_ sender: NSButton) {
        let tools: [ToolType] = [.pen, .highlighter, .marker, .eraser, .arrow, .rectangle, .circle]
        if sender.tag >= 0 && sender.tag < tools.count {
            DrawingManager.shared.currentTool = tools[sender.tag]
            
            // Highlight selected tool
            if let hudView = sender.superview {
                for subview in hudView.subviews {
                    if let btn = subview as? NSButton, btn.tag >= 0 && btn.tag < 7 {
                        btn.layer?.backgroundColor = btn.tag == sender.tag
                            ? NSColor.systemBlue.withAlphaComponent(0.25).cgColor
                            : NSColor.white.withAlphaComponent(0.1).cgColor
                    }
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
        
        // Update size value
        if let vibrancyView = overlayWindow?.contentView?.subviews.compactMap({ $0 as? NSVisualEffectView }).first,
           let sizeValue = objc_getAssociatedObject(vibrancyView, "sizeValue") as? NSTextField {
            sizeValue.stringValue = "\(sender.integerValue)"
        }
    }
    
    @objc private func undoAction() {
        DrawingManager.shared.undo()
    }
    
    @objc private func clearAction() {
        DrawingManager.shared.clear()
    }
}
#endif
