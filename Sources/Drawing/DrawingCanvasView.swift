import SwiftUI
import Combine

// MARK: - Laser Pointer Manager
final class LaserPointerManager: ObservableObject {
    @Published var position: CGPoint = .zero
    @Published var isHidden = true
    
    private var hideTimer: Timer?
    
    func show(at point: CGPoint) {
        position = point
        isHidden = false
        
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                self?.isHidden = true
            }
        }
    }
}

// MARK: - Drawing Canvas Wrapper for macOS
#if os(macOS)
import AppKit
import Combine

final class DrawingCanvasViewWrapper: NSView {
    private let drawingManager = DrawingManager.shared
    private var laserPointer = LaserPointerManager()
    var isPassthroughMode = false
    var toolbarRect: NSRect?
    
    private var cancellables = Set<AnyCancellable>()
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = .clear
        setupObservation()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.backgroundColor = .clear
        setupObservation()
    }
    
    private func setupObservation() {
        // Observe elements changes to redraw when undo/clear happens
        drawingManager.$elements
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.needsDisplay = true
            }
            .store(in: &cancellables)
    }
    
    deinit {
        cancellables.removeAll()
    }
    
    private func isInToolbarArea(_ point: NSPoint) -> Bool {
        guard let rect = toolbarRect else { return false }
        return NSPointInRect(point, rect)
    }
    
    override func mouseDown(with event: NSEvent) {
        guard !isPassthroughMode else { return }
        
        let location = convert(event.locationInWindow, from: nil)
        
        // Ignore clicks in toolbar area
        if isInToolbarArea(location) {
            return
        }
        
        if drawingManager.currentTool == .eraser {
            drawingManager.eraseElements(at: location)
        } else {
            drawingManager.beginStroke(at: location)
        }
        needsDisplay = true
    }
    
    override func mouseDragged(with event: NSEvent) {
        guard !isPassthroughMode else { return }
        
        let location = convert(event.locationInWindow, from: nil)
        
        // Ignore drags in toolbar area
        if isInToolbarArea(location) {
            return
        }
        
        if drawingManager.currentTool == .eraser {
            drawingManager.eraseElements(at: location)
        } else {
            drawingManager.continueStroke(to: location)
        }
        
        if drawingManager.currentTool == .laserPointer {
            laserPointer.show(at: location)
        }
        needsDisplay = true
    }
    
    override func mouseUp(with event: NSEvent) {
        guard !isPassthroughMode else { return }
        
        let location = convert(event.locationInWindow, from: nil)
        
        // Ignore in toolbar area
        if isInToolbarArea(location) {
            return
        }
        
        if drawingManager.currentTool != .eraser && drawingManager.currentTool != .laserPointer {
            drawingManager.continueStroke(to: location)
            drawingManager.endStroke()
        }
        needsDisplay = true
    }
    
    override var acceptsFirstResponder: Bool { true }
    
    override func hitTest(_ point: CGPoint) -> NSView? {
        // In passthrough mode, don't capture any mouse events
        if isPassthroughMode {
            return nil
        }
        return super.hitTest(point)
    }
    
    override func keyDown(with event: NSEvent) {
        // Cmd+Z = Undo
        if event.modifierFlags.contains(.command) && event.keyCode == 6 {
            drawingManager.undo()
            needsDisplay = true
            return
        }
        // Cmd+Shift+Z = Redo
        if event.modifierFlags.contains(.command) && event.modifierFlags.contains(.shift) && event.keyCode == 6 {
            drawingManager.redo()
            needsDisplay = true
            return
        }
        // Escape = End stroke
        if event.keyCode == 53 {
            drawingManager.endStroke()
            needsDisplay = true
            return
        }
        super.keyDown(with: event)
    }
    
    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        
        // Draw all elements
        drawingManager.drawElements(in: context, size: bounds.size)
        
        // Draw laser pointer
        if drawingManager.currentTool == .laserPointer && !laserPointer.isHidden {
            let pos = laserPointer.position
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 0.3))
            context.fillEllipse(in: CGRect(x: pos.x - 40, y: pos.y - 40, width: 80, height: 80))
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            context.fillEllipse(in: CGRect(x: pos.x - 6, y: pos.y - 6, width: 12, height: 12))
        }
    }
}
#endif

// MARK: - Drawing Element View (for reference)
struct DrawingElementView: View {
    let element: DrawingElement
    let size: CGSize
    
    var body: some View {
        Canvas { context, canvasSize in
            guard element.points.count > 1 else { return }
            
            let path = createPath(for: element, in: canvasSize)
            
            var strokeStyle = StrokeStyle(
                lineWidth: element.settings.width,
                lineCap: .round,
                lineJoin: .round
            )
            
            let color = Color(element.settings.color)
            
            if element.tool == .highlighter || element.settings.opacity < 1.0 {
                context.stroke(path, with: .color(color.opacity(element.settings.opacity)), style: strokeStyle)
            } else {
                context.stroke(path, with: .color(color), style: strokeStyle)
            }
        }
    }
    
    private func createPath(for element: DrawingElement, in size: CGSize) -> Path {
        var path = Path()
        let points = element.points
        
        guard points.count > 1 else { return path }
        
        if points.count > 0 {
            path.move(to: CGPoint(x: points[0].x, y: size.height - points[0].y))
            
            for point in points.dropFirst() {
                path.addLine(to: CGPoint(x: point.x, y: size.height - point.y))
            }
        }
        
        return path
    }
}
