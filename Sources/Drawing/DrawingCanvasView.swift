import SwiftUI
import Combine

// MARK: - Drawing Canvas View (Platform-Agnostic)
struct DrawingCanvasView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @EnvironmentObject var overlayEngine: OverlayEngine
    @StateObject private var laserPointer = LaserPointerManager()
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Transparent background
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // Handle tap for shape tools
                    }
                
                // Draw all elements
                ForEach(drawingManager.elements) { element in
                    DrawingElementView(element: element, size: geometry.size)
                }
                
                // Current drawing element
                if let element = drawingManager.currentElement {
                    DrawingElementView(element: element, size: geometry.size)
                }
                
                // Laser pointer overlay
                if drawingManager.currentTool == .laserPointer {
                    LaserPointerView(manager: laserPointer)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            #if os(iOS)
            .gesture(drawingGesture)
            #endif
        }
    }
    
    #if os(iOS)
    // MARK: - iOS Gesture Handling
    private var drawingGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                handleDrag(value)
            }
            .onEnded { value in
                handleDragEnd(value)
            }
    }
    
    private func handleDrag(_ value: DragGesture.Value) {
        switch drawingManager.currentTool {
        case .arrow, .rectangle, .circle:
            if !drawingManager.isDrawing {
                drawingManager.beginStroke(at: value.startLocation)
            }
            drawingManager.continueStroke(to: value.location)
        default:
            if !drawingManager.isDrawing {
                drawingManager.beginStroke(at: value.location)
            }
            drawingManager.continueStroke(to: value.location)
        }
        
        if drawingManager.currentTool == .laserPointer {
            laserPointer.show(at: value.location)
        }
    }
    
    private func handleDragEnd(_ value: DragGesture.Value) {
        if drawingManager.currentTool == .laserPointer {
            laserPointer.show(at: value.location)
        } else {
            drawingManager.endStroke()
        }
    }
    #endif
}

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

// MARK: - Laser Pointer View
struct LaserPointerView: View {
    @ObservedObject var manager: LaserPointerManager
    
    var body: some View {
        Circle()
            .fill(.red.opacity(0.3))
            .frame(width: 80, height: 80)
            .overlay(
                Circle()
                    .fill(.red)
                    .frame(width: 12, height: 12)
            )
            .position(manager.position)
            .opacity(manager.isHidden ? 0 : 1)
    }
}

// MARK: - Drawing Canvas Wrapper for macOS (NSView with mouse tracking)
#if os(macOS)
final class DrawingCanvasViewWrapper: NSView {
    private let drawingManager = DrawingManager.shared
    private var laserPointer = LaserPointerManager()
    var isPassthroughMode = false
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }
    
    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = .clear
    }
    
    override func mouseDown(with event: NSEvent) {
        guard !isPassthroughMode else { return }
        
        let location = convertToDrawingCoordinates(event.locationInWindow)
        
        if drawingManager.currentTool == .eraser {
            drawingManager.eraseElements(at: location)
        } else {
            drawingManager.beginStroke(at: location)
        }
        needsDisplay = true
    }
    
    override func mouseDragged(with event: NSEvent) {
        guard !isPassthroughMode else { return }
        
        let location = convertToDrawingCoordinates(event.locationInWindow)
        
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
        
        let location = convertToDrawingCoordinates(event.locationInWindow)
        
        if drawingManager.currentTool != .eraser && drawingManager.currentTool != .laserPointer {
            drawingManager.continueStroke(to: location)
            drawingManager.endStroke()
        }
        needsDisplay = true
    }
    
    private func convertToDrawingCoordinates(_ point: CGPoint) -> CGPoint {
        // Convert from window coordinates to drawing coordinates
        // Window origin is top-left, drawing uses bottom-left origin
        let windowPoint = convert(point, from: nil)
        return CGPoint(x: windowPoint.x, y: bounds.height - windowPoint.y)
    }
    
    #if os(macOS)
    override var acceptsFirstResponder: Bool { true }
    #endif
    
    override func keyDown(with event: NSEvent) {
        // Handle undo/redo with Cmd+Z and Cmd+Shift+Z
        if event.modifierFlags.contains(.command) {
            if event.keyCode == 6 { // Z key
                if event.modifierFlags.contains(.shift) {
                    drawingManager.redo()
                    needsDisplay = true
                    return
                } else {
                    drawingManager.undo()
                    needsDisplay = true
                    return
                }
            }
        }
        
        // Handle Escape to clear current stroke
        if event.keyCode == 53 {
            drawingManager.endStroke()
            needsDisplay = true
            return
        }
        
        super.keyDown(with: event)
    }
    
    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        
        let size = CGSize(width: bounds.width, height: bounds.height)
        drawingManager.drawElements(in: context, size: size)
        
        if drawingManager.currentTool == .laserPointer && !laserPointer.isHidden {
            drawLaserPointer(in: context)
        }
    }
    
    private func drawLaserPointer(in context: CGContext) {
        let pos = laserPointer.position
        
        let glow = CGColor(red: 1, green: 0, blue: 0, alpha: 0.8)
        context.setFillColor(glow)
        context.fillEllipse(in: CGRect(x: pos.x - 40, y: pos.y - 40, width: 80, height: 80))
        
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fillEllipse(in: CGRect(x: pos.x - 6, y: pos.y - 6, width: 12, height: 12))
    }
}

// MARK: - Overlay Canvas View
struct OverlayCanvasView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DrawingCanvasViewWrapper(frame: .zero)
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif

// MARK: - Drawing Element View
struct DrawingElementView: View {
    @EnvironmentObject private var drawingManager: DrawingManager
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
        
        let smoothedPoints = drawingManager.smoothPoints(points)
        
        if smoothedPoints.count > 0 {
            path.move(to: CGPoint(x: smoothedPoints[0].x, y: size.height - smoothedPoints[0].y))
            
            for point in smoothedPoints.dropFirst() {
                path.addLine(to: CGPoint(x: point.x, y: size.height - point.y))
            }
            
            switch element.tool {
            case .arrow:
                if let last = smoothedPoints.last, let secondLast = smoothedPoints.dropLast().last {
                    path = addArrowHead(to: path, from: secondLast, to: last, size: size)
                }
            case .rectangle, .circle:
                if let first = smoothedPoints.first, let last = smoothedPoints.last {
                    path = addShape(path: path, element: element, size: size)
                }
            default:
                break
            }
        }
        
        return path
    }
    
    private func addArrowHead(to path: Path, from: CGPoint, to: CGPoint, size: CGSize) -> Path {
        var arrowPath = path
        let angle = atan2(to.y - from.y, to.x - from.x)
        let arrowLength: CGFloat = 20
        let arrowWidth: CGFloat = 10
        
        let tip = CGPoint(x: to.x, y: size.height - to.y)
        let leftPoint = CGPoint(
            x: to.x - arrowLength * cos(angle - .pi / 6),
            y: (size.height - to.y) - arrowLength * sin(angle - .pi / 6)
        )
        let rightPoint = CGPoint(
            x: to.x - arrowLength * cos(angle + .pi / 6),
            y: (size.height - to.y) - arrowLength * sin(angle + .pi / 6)
        )
        
        arrowPath.move(to: tip)
        arrowPath.addLine(to: CGPoint(x: leftPoint.x, y: size.height - leftPoint.y))
        arrowPath.move(to: tip)
        arrowPath.addLine(to: CGPoint(x: rightPoint.x, y: size.height - rightPoint.y))
        
        return arrowPath
    }
    
    private func addShape(path: Path, element: DrawingElement, size: CGSize) -> Path {
        guard let first = element.points.first, let last = element.points.last else { return path }
        
        let minX = min(first.x, last.x)
        let maxX = max(first.x, last.x)
        let minY = min(first.y, last.y)
        let maxY = max(first.y, last.y)
        
        let rect = CGRect(x: minX, y: size.height - maxY, width: maxX - minX, height: maxY - minY)
        
        switch element.tool {
        case .rectangle:
            return Path(rect)
        case .circle:
            return Path(ellipseIn: rect)
        default:
            return path
        }
    }
}
