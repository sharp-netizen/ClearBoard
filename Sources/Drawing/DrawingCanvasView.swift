import SwiftUI
import PencilKit

// MARK: - Drawing Canvas View (Platform-Agnostic)
struct DrawingCanvasView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @EnvironmentObject var overlayEngine: OverlayEngine
    @StateObject private var laserPointer = LaserPointerManager()
    
    #if os(macOS)
    @State private var lastMouseLocation: CGPoint = .zero
    #endif
    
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
            // Shape tools: start on press, update on drag
            if !drawingManager.isDrawing {
                drawingManager.beginStroke(at: value.startLocation)
            }
            drawingManager.continueStroke(to: value.location)
        default:
            // Freehand tools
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
    
    #else
    // MARK: - macOS Event Handling
    private func handleMouseMove(_ event: NSEvent) {
        let location = event.locationInWindow
        
        if drawingManager.isDrawing {
            drawingManager.continueStroke(to: location)
        }
        
        if drawingManager.currentTool == .laserPointer {
            laserPointer.show(at: location)
        }
        
        lastMouseLocation = location
    }
    
    private func handleMouseDown(_ event: NSEvent) {
        let location = event.locationInWindow
        drawingManager.beginStroke(at: location)
    }
    
    private func handleMouseUp(_ event: NSEvent) {
        drawingManager.endStroke()
    }
    
    private func handleKeyDown(_ event: NSEvent) {
        switch event.keyCode {
        case 53: // Escape
            drawingManager.endStroke()
        case 51: // Backspace/Delete
            drawingManager.undo()
        default:
            break
        }
    }
    #endif
}

// MARK: - Drawing Element View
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
            
            if element.tool == .highlighter || element.settings.opacity < 1.0 {
                context.stroke(path, with: .color(.blue.opacity(element.settings.opacity)), style: strokeStyle)
            } else {
                context.stroke(path, with: .color(.blue), style: strokeStyle)
            }
            
            // Draw arrowhead for arrow tool
            if element.tool == .arrow, let start = element.points.first, let end = element.points.last {
                let arrowPath = createArrowHead(from: start, to: end, width: element.settings.width)
                context.stroke(arrowPath, with: .color(.blue), style: strokeStyle)
            }
        }
    }
    
    private func createPath(for element: DrawingElement, in canvasSize: CGSize) -> Path {
        let points = element.points
        
        guard points.count > 1 else {
            return Path { path in
                if let point = points.first {
                    path.move(to: point)
                }
            }
        }
        
        return Path { path in
            path.move(to: points[0])
            
            if element.tool == .arrow || element.tool == .rectangle || element.tool == .circle {
                // For shapes, use last two points
                path.addLines([points[points.count - 2], points[points.count - 1]])
            } else {
                // Smooth curve for freehand
                if points.count == 2 {
                    path.addLine(to: points[1])
                } else {
                    let smoothed = smoothPoints(points)
                    for point in smoothed.dropFirst() {
                        path.addLine(to: point)
                    }
                }
            }
        }
    }
    
    private func createArrowHead(from start: CGPoint, to end: CGPoint, width: CGFloat) -> Path {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let arrowLength: CGFloat = width * 4 + 10
        let arrowAngle: CGFloat = .pi / 6
        
        let tip = end
        let leftPoint = CGPoint(
            x: end.x - arrowLength * cos(angle - arrowAngle),
            y: end.y - arrowLength * sin(angle - arrowAngle)
        )
        let rightPoint = CGPoint(
            x: end.x - arrowLength * cos(angle + arrowAngle),
            y: end.y - arrowLength * sin(angle + arrowAngle)
        )
        
        return Path { path in
            path.move(to: tip)
            path.addLine(to: leftPoint)
            path.move(to: tip)
            path.addLine(to: rightPoint)
        }
    }
    
    private func smoothPoints(_ points: [CGPoint]) -> [CGPoint] {
        guard points.count > 2 else { return points }
        
        var smoothed: [CGPoint] = [points[0]]
        
        for i in 1..<points.count - 1 {
            let prev = points[i - 1]
            let curr = points[i]
            let next = points[i + 1]
            
            let smoothedPoint = CGPoint(
                x: (prev.x + curr.x * 2 + next.x) / 4,
                y: (prev.y + curr.y * 2 + next.y) / 4
            )
            smoothed.append(smoothedPoint)
        }
        
        smoothed.append(points.last!)
        return smoothed
    }
}

// MARK: - Laser Pointer View
struct LaserPointerView: View {
    @ObservedObject var manager: LaserPointerManager
    
    var body: some View {
        Canvas { context, size in
            guard !manager.isHidden else { return }
            
            // Glow effect
            let glow = RadialGradient(
                gradient: Gradient(colors: [
                    .red.opacity(0.8),
                    .red.opacity(0.4),
                    .red.opacity(0.0)
                ]),
                center: UnitPoint(x: manager.position.x / size.width, y: manager.position.y / size.height),
                startRadius: 5,
                endRadius: 40
            )
            
            context.fill(Circle().path(in: CGRect(
                x: manager.position.x - 40,
                y: manager.position.y - 40,
                width: 80,
                height: 80
            )), with: .color(.red.opacity(0.3)))
            
            // Core dot
            context.fill(Circle().path(in: CGRect(
                x: manager.position.x - 6,
                y: manager.position.y - 6,
                width: 12,
                height: 12
            )), with: .color(.red))
        }
        .allowsHitTesting(false)
    }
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
            withAnimation(.easeOut(duration: 0.3)) {
                self?.isHidden = true
            }
        }
    }
}

// MARK: - Drawing Canvas View Wrapper with Mouse Tracking
#if os(macOS)
final class DrawingCanvasViewWrapper: NSView {
    private var hostingView: NSView?
    private let drawingManager = DrawingManager.shared
    private var isMouseDown = false
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }
    
    private func setup() {
        let canvasView = DrawingCanvasView()
            .environmentObject(DrawingManager.shared)
            .environmentObject(OverlayEngine.shared)
        
        let hostingView = NSHostingView(rootView: canvasView)
        self.addSubview(hostingView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: self.topAnchor),
            hostingView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            hostingView.bottomAnchor.constraint(equalTo: self.bottomAnchor)
        ])
        
        self.hostingView = hostingView
    }
    
    override func mouseDown(with event: NSEvent) {
        isMouseDown = true
        let location = self.convert(event.locationInWindow, from: nil)
        drawingManager.beginStroke(at: location)
    }
    
    override func mouseDragged(with event: NSEvent) {
        let location = self.convert(event.locationInWindow, from: nil)
        drawingManager.continueStroke(to: location)
    }
    
    override func mouseUp(with event: NSEvent) {
        isMouseDown = false
        let location = self.convert(event.locationInWindow, from: nil)
        drawingManager.continueStroke(to: location)
        drawingManager.endStroke()
    }
    
    override func mouseMoved(with event: NSEvent) {
        let location = self.convert(event.locationInWindow, from: nil)
        if drawingManager.currentTool == .laserPointer {
            // Laser pointer is handled via HotkeyManager subscription
        }
    }
    
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: // Escape
            drawingManager.endStroke()
        case 51: // Backspace/Delete
            drawingManager.undo()
        default:
            super.keyDown(with: event)
        }
    }
    
    override var acceptsFirstResponder: Bool { true }
}

// MARK: - Overlay Canvas View (macOS toolbar integration)
struct OverlayCanvasView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DrawingCanvasViewWrapper(frame: .zero)
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif
