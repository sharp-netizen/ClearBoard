import SwiftUI
import Combine
import PencilKit

// MARK: - Tool Types
enum ToolType: String, CaseIterable, Identifiable, Codable {
    case pen
    case highlighter
    case marker
    case eraser
    case arrow
    case rectangle
    case circle
    case laserPointer
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .pen: return "pencil"
        case .highlighter: return "highlighter"
        case .marker: return "pencil.tip"
        case .eraser: return "eraser"
        case .arrow: return "arrow.right"
        case .rectangle: return "rectangle"
        case .circle: return "circle"
        case .laserPointer: return "dot.circle"
        }
    }
    
    var displayName: String {
        switch self {
        case .pen: return "Pen"
        case .highlighter: return "Highlighter"
        case .marker: return "Marker"
        case .eraser: return "Eraser"
        case .arrow: return "Arrow"
        case .rectangle: return "Rectangle"
        case .circle: return "Circle"
        case .laserPointer: return "Laser Pointer"
        }
    }
}

// MARK: - Stroke Settings
struct StrokeSettings {
    var color: CGColor = CGColor(red: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)
    var width: CGFloat = 3.0
    var opacity: CGFloat = 1.0
    
    static let `default` = StrokeSettings()
    
    static let presets: [(name: String, settings: StrokeSettings)] = [
        ("Thin", StrokeSettings(width: 1.0)),
        ("Medium", StrokeSettings(width: 3.0)),
        ("Thick", StrokeSettings(width: 6.0)),
        ("Extra Bold", StrokeSettings(width: 10.0))
    ]
}

// MARK: - Drawing Element
struct DrawingElement: Identifiable, Equatable {
    let id: UUID
    var tool: ToolType
    var points: [CGPoint]
    var settings: StrokeSettings
    var createdAt: Date
    
    init(id: UUID = UUID(), tool: ToolType, points: [CGPoint], settings: StrokeSettings) {
        self.id = id
        self.tool = tool
        self.points = points
        self.settings = settings
        self.createdAt = Date()
    }
    
    static func == (lhs: DrawingElement, rhs: DrawingElement) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Drawing Manager (Platform-Agnostic)
final class DrawingManager: ObservableObject {
    static let shared = DrawingManager()
    
    @Published var elements: [DrawingElement] = []
    @Published var currentTool: ToolType = .pen
    @Published var strokeSettings: StrokeSettings = .default
    @Published var isDrawing = false
    @Published var currentElement: DrawingElement?
    
    private var undoStack: [[DrawingElement]] = []
    private var redoStack: [[DrawingElement]] = []
    private let maxUndoLevels = 50
    
    private init() {}
    
    // MARK: - Drawing Operations
    func beginStroke(at point: CGPoint) {
        saveStateForUndo()
        
        let element = DrawingElement(
            tool: currentTool,
            points: [point],
            settings: strokeSettings
        )
        
        currentElement = element
        elements.append(element)
        isDrawing = true
    }
    
    func continueStroke(to point: CGPoint) {
        guard var element = currentElement, isDrawing else { return }
        
        element.points.append(point)
        elements.removeLast()
        elements.append(element)
        currentElement = element
    }
    
    func endStroke() {
        isDrawing = false
        currentElement = nil
        redoStack.removeAll()
    }
    
    // MARK: - Undo/Redo
    func undo() {
        guard let state = undoStack.popLast() else { return }
        redoStack.append(elements)
        elements = state
    }
    
    func redo() {
        guard let state = redoStack.popLast() else { return }
        undoStack.append(elements)
        elements = state
    }
    
    // MARK: - Clear Operations
    func clear() {
        saveStateForUndo()
        elements.removeAll()
        currentElement = nil
    }
    
    func clearAll() {
        elements.removeAll()
        undoStack.removeAll()
        redoStack.removeAll()
    }
    
    // MARK: - Eraser
    func eraseElements(at point: CGPoint, threshold: CGFloat = 15) {
        saveStateForUndo()
        elements.removeAll { element in
            // Check if point is close to any point in the element
            for pt in element.points {
                let distance = hypot(pt.x - point.x, pt.y - point.y)
                if distance < threshold {
                    return true
                }
            }
            return false
        }
    }
    
    // MARK: - Export
    func exportAsImage(size: CGSize, backgroundImage: CGImage? = nil) -> CGImage {
        #if os(iOS)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            if let bgImage = backgroundImage {
                context.cgContext.draw(bgImage, in: CGRect(origin: .zero, size: size))
            } else {
                context.cgContext.setFillColor(CGColor.clear)
                context.cgContext.fill(CGRect(origin: .zero, size: size))
            }
            for element in elements {
                drawElement(element, in: context.cgContext)
            }
        }
        #else
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), 
                                      bitsPerComponent: 8, bytesPerRow: Int(size.width) * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)) else {
            return backgroundImage ?? CGImage.createPlaceholder(width: Int(size.width), height: Int(size.height))
        }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        
        if let bgImage = backgroundImage {
            context.draw(bgImage, in: CGRect(origin: .zero, size: size))
        } else {
            context.setFillColor(CGColor.clear)
            context.fill(CGRect(origin: .zero, size: size))
        }
        for element in elements {
            drawElement(element, in: context)
        }
        return context.makeImage() ?? CGImage.createPlaceholder(width: Int(size.width), height: Int(size.height))
        #endif
    }
    
    // MARK: - Private Helpers
    private func saveStateForUndo() {
        undoStack.append(elements)
        if undoStack.count > maxUndoLevels {
            undoStack.removeFirst()
        }
    }
    
    private func drawElement(_ element: DrawingElement, in context: CGContext) {
        guard element.points.count > 1 else { return }
        
        context.setStrokeColor(element.settings.color)
        context.setLineWidth(element.settings.width * element.settings.opacity)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        
        switch element.tool {
        case .arrow:
            drawArrow(element, in: context)
        case .rectangle:
            drawRectangle(element, in: context)
        case .circle:
            drawCircle(element, in: context)
        default:
            drawFreehand(element, in: context)
        }
    }
    
    private func drawFreehand(_ element: DrawingElement, in context: CGContext) {
        context.move(to: element.points[0])
        
        if element.points.count == 2 {
            context.addLine(to: element.points[1])
        } else {
            // Smooth curve through points
            let smoothedPoints = smoothPoints(element.points)
            for point in smoothedPoints.dropFirst() {
                context.addLine(to: point)
            }
        }
        
        context.strokePath()
    }
    
    private func drawArrow(_ element: DrawingElement, in context: CGContext) {
        guard let start = element.points.first,
              let end = element.points.last else { return }
        
        // Draw line
        context.move(to: start)
        context.addLine(to: end)
        context.strokePath()
        
        // Draw arrowhead
        let arrowLength: CGFloat = 20
        let angle = atan2(end.y - start.y, end.x - start.x)
        
        context.move(to: end)
        context.addLine(to: CGPoint(
            x: end.x - arrowLength * cos(angle - .pi / 6),
            y: end.y - arrowLength * sin(angle - .pi / 6)
        ))
        context.move(to: end)
        context.addLine(to: CGPoint(
            x: end.x - arrowLength * cos(angle + .pi / 6),
            y: end.y - arrowLength * sin(angle + .pi / 6)
        ))
        context.strokePath()
    }
    
    private func drawRectangle(_ element: DrawingElement, in context: CGContext) {
        guard let start = element.points.first,
              let end = element.points.last else { return }
        
        let rect = CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
        context.stroke(rect)
    }
    
    private func drawCircle(_ element: DrawingElement, in context: CGContext) {
        guard let start = element.points.first,
              let end = element.points.last else { return }
        
        let rect = CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
        context.strokeEllipse(in: rect)
    }
    
    func smoothPoints(_ points: [CGPoint]) -> [CGPoint] {
        guard points.count > 2 else { return points }
        
        // Simple moving average smoothing
        var smoothed: [CGPoint] = [points[0]]
        
        for i in 1..<points.count - 1 {
            let prev = points[i - 1]
            let curr = points[i]
            let next = points[i + 1]
            
            let smoothedPoint = CGPoint(
                x: (prev.x + curr.x + next.x) / 3,
                y: (prev.y + curr.y + next.y) / 3
            )
            smoothed.append(smoothedPoint)
        }
        
        smoothed.append(points.last!)
        return smoothed
    }
    
    // MARK: - Drawing for NSView
    public func drawElements(in context: CGContext, size: CGSize) {
        for element in elements {
            drawElement(element, in: context)
        }
        // Draw current element being drawn
        if let current = currentElement {
            drawElement(current, in: context)
        }
    }
}

// MARK: - CGImage Extension
extension CGImage {
    static func createPlaceholder(width: Int, height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height,
                               bitsPerComponent: 8, bytesPerRow: width * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor.clear)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }
}
