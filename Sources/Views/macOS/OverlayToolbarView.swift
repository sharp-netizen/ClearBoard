import SwiftUI

// MARK: - Simple Toolbar Host (Absolute positioning, no constraints)
final class ToolbarHost: NSView {
    private var containerView: NSView!
    private var toolButton: NSButton!
    private var passthroughButton: NSButton!
    private var undoButton: NSButton!
    private var redoButton: NSButton!
    private var clearButton: NSButton!
    private var closeButton: NSButton!
    
    init() {
        super.init(frame: .zero)
        setupToolbar()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupToolbar() {
        // Container view with background
        containerView = NSView(frame: .zero)
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = NSColor(white: 0.15, alpha: 0.95).cgColor
        containerView.layer?.cornerRadius = 12
        addSubview(containerView)
        
        // Position buttons absolutely - no constraints
        var x: CGFloat = 12
        let y: CGFloat = 10
        let buttonSize: CGFloat = 28
        let spacing: CGFloat = 4
        
        // Tool button (larger)
        toolButton = NSButton(frame: NSRect(x: x, y: y, width: 80, height: buttonSize))
        toolButton.image = NSImage(named: DrawingManager.shared.currentTool.icon)
        toolButton.title = DrawingManager.shared.currentTool.displayName
        toolButton.target = self
        toolButton.action = #selector(cycleTool)
        toolButton.setButtonType(.momentaryChange)
        toolButton.bezelStyle = .rounded
        containerView.addSubview(toolButton)
        x += 88
        
        // Color buttons (smaller)
        let colors: [NSColor] = [.red, .orange, .yellow, .green, .blue, .purple, .white, .black]
        for color in colors {
            let btn = NSButton(frame: NSRect(x: x, y: y + 6, width: 16, height: 16))
            btn.wantsLayer = true
            btn.layer?.backgroundColor = color.cgColor
            btn.layer?.cornerRadius = 6
            btn.tag = colors.firstIndex(of: color) ?? 0
            btn.target = self
            btn.action = #selector(colorChanged)
            containerView.addSubview(btn)
            x += 20
        }
        
        x += spacing
        
        // Undo
        undoButton = NSButton(frame: NSRect(x: x, y: y, width: buttonSize, height: buttonSize))
        undoButton.image = NSImage(named: "arrow.uturn.backward")
        undoButton.target = self
        undoButton.action = #selector(undoAction)
        undoButton.setButtonType(.momentaryChange)
        undoButton.bezelStyle = .texturedSquare
        undoButton.isBordered = false
        containerView.addSubview(undoButton)
        x += buttonSize + spacing
        
        // Redo
        redoButton = NSButton(frame: NSRect(x: x, y: y, width: buttonSize, height: buttonSize))
        redoButton.image = NSImage(named: "arrow.uturn.forward")
        redoButton.target = self
        redoButton.action = #selector(redoAction)
        redoButton.setButtonType(.momentaryChange)
        redoButton.bezelStyle = .texturedSquare
        redoButton.isBordered = false
        containerView.addSubview(redoButton)
        x += buttonSize + spacing
        
        // Passthrough
        passthroughButton = NSButton(frame: NSRect(x: x, y: y, width: buttonSize, height: buttonSize))
        passthroughButton.image = NSImage(named: "hand.draw")
        passthroughButton.target = self
        passthroughButton.action = #selector(togglePassthrough)
        passthroughButton.setButtonType(.momentaryChange)
        passthroughButton.bezelStyle = .texturedSquare
        passthroughButton.isBordered = false
        passthroughButton.tag = 0
        containerView.addSubview(passthroughButton)
        x += buttonSize + spacing
        
        // Clear
        clearButton = NSButton(frame: NSRect(x: x, y: y, width: buttonSize, height: buttonSize))
        clearButton.image = NSImage(named: "trash")
        clearButton.target = self
        clearButton.action = #selector(clearAction)
        clearButton.setButtonType(.momentaryChange)
        clearButton.bezelStyle = .texturedSquare
        clearButton.isBordered = false
        clearButton.contentTintColor = .systemRed
        containerView.addSubview(clearButton)
        x += buttonSize + spacing
        
        // Close
        closeButton = NSButton(frame: NSRect(x: x, y: y, width: buttonSize, height: buttonSize))
        closeButton.image = NSImage(named: "xmark.circle.fill")
        closeButton.target = self
        closeButton.action = #selector(closeAction)
        closeButton.setButtonType(.momentaryChange)
        closeButton.bezelStyle = .texturedSquare
        closeButton.isBordered = false
        closeButton.contentTintColor = .secondaryLabelColor
        containerView.addSubview(closeButton)
        x += buttonSize
        
        // Set container frame
        let containerWidth = x + 12
        let containerHeight: CGFloat = 48
        containerView.frame = NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight)
        
        // Set our frame
        frame = NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight)
    }
    
    @objc private func cycleTool() {
        let tools = ToolType.allCases
        if let currentIndex = tools.firstIndex(of: DrawingManager.shared.currentTool) {
            let nextIndex = (currentIndex + 1) % tools.count
            DrawingManager.shared.currentTool = tools[nextIndex]
            toolButton.image = NSImage(named: tools[nextIndex].icon)
            toolButton.title = tools[nextIndex].displayName
        }
    }
    
    @objc private func colorChanged(_ sender: NSButton) {
        let colors: [NSColor] = [.red, .orange, .yellow, .green, .blue, .purple, .white, .black]
        if sender.tag >= 0 && sender.tag < colors.count {
            DrawingManager.shared.strokeSettings.color = colors[sender.tag].cgColor
        }
    }
    
    @objc private func undoAction() {
        DrawingManager.shared.undo()
    }
    
    @objc private func redoAction() {
        DrawingManager.shared.redo()
    }
    
    @objc private func togglePassthrough() {
        OverlayEngine.shared.togglePassthrough()
        passthroughButton.tag = passthroughButton.tag == 0 ? 1 : 0
        passthroughButton.image = NSImage(named: passthroughButton.tag == 0 ? "hand.draw" : "hand.point.up.left")
    }
    
    @objc private func clearAction() {
        DrawingManager.shared.clear()
    }
    
    @objc private func closeAction() {
        OverlayEngine.shared.deactivate()
    }
}
