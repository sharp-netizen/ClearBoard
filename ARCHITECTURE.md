# ClearBoard - Technical Architecture Document

## Overview
ClearBoard is a cross-platform screen annotation utility for macOS (14+) and iPadOS (17+) that provides a transparent, global overlay for real-time drawing and annotation over any application.

## Target Platforms
- **macOS 14+** (Sonoma and later) - Uses SwiftUI + AppKit for optimal window management
- **iPadOS 17+** - Uses SwiftUI + PencilKit for pressure-sensitive drawing

## Core Architecture

```
┌─────────────────────────────────────────────────────┐
│                  ClearBoard App                      │
├─────────────────────────────────────────────────────┤
│  ┌─────────────┐  ┌─────────────┐  ┌──────────────┐ │
│  │  Overlay    │  │  Drawing    │  │  Export      │ │
│  │  Engine     │  │  Toolkit    │  │  Manager     │ │
│  └──────┬──────┘  └──────┬──────┘  └──────┬───────┘ │
│         │                │                 │         │
│  ┌──────┴────────────────┴─────────────────┴───────┐ │
│  │              Shared Core Module                   │ │
│  │  • State Management  • Hotkey System  • IPC      │ │
│  └───────────────────────────────────────────────────┘ │
│  ┌───────────────────────────────────────────────────┐ │
│  │              Platform Layer                        │ │
│  │  macOS: NSWindow + CGWindow API                   │ │
│  │  iPadOS: UIWindow + PencilKit                     │ │
│  └───────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────┘
```

---

## 1. Overlay Engine

### macOS Implementation
```swift
class OverlayWindow: NSWindow {
    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing backingStoreType: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        
        // Transparent background with click-through capability
        self.isOpaque = false
        self.backgroundColor = .clear
        self.ignoresMouseEvents = false  // Toggled based on mode
        self.level = .screenSaver  // Topmost overlay
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresMinimize]
    }
}
```

### iPadOS Implementation
```swift
struct OverlayView: View {
    @StateObject private var drawingManager = DrawingManager()
    @State private var isPassthrough = false
    
    var body: some View {
        ZStack {
            // Transparent canvas
            CanvasView(drawing: $drawingManager.currentDrawing)
                .allowsHitTesting(!isPassthrough)
            
            // Floating Action Button
            FloatingActionButton(action: toggleOverlay)
                .position(x: UIScreen.main.bounds.width - 50, y: UIScreen.main.bounds.height - 100)
        }
        .frame(width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.height)
    }
}
```

### Key Considerations
- **Window Level**: Use `.screenSaver` (macOS) / `UIWindow.Level` values appropriately
- **Spaces/Mission Control**: Opt-in via `collectionBehavior`
- **Performance**: Use Metal/Core Animation for smooth rendering
- **Accessibility**: Ensure VoiceOver can navigate overlay controls

---

## 2. Drawing Toolkit

### Unified Drawing Interface
```swift
protocol DrawingTool {
    var strokeColor: CGColor { get set }
    var strokeWidth: CGFloat { get set }
    var opacity: CGFloat { get set }
    
    func draw(in context: CGContext, from points: [CGPoint])
}

enum ToolType: String, CaseIterable {
    case pen
    case highlighter
    case arrow
    case rectangle
    case circle
    case laserPointer
    case eraser
}
```

### PencilKit Integration (iPadOS)
```swift
import PencilKit

class DrawingManager: ObservableObject {
    @Published var canvasView: PKCanvasView!
    @Published var selectedTool: ToolType = .pen
    
    func setupCanvas() {
        canvasView = PKCanvasView()
        canvasView.drawingPolicy = .anyInput
        canvasView.tool = PKInkingTool(.pen, color: .blue, width: 3)
    }
    
    // Pressure sensitivity automatically handled by PencilKit
    var currentTool: PKInkingTool {
        switch selectedTool {
        case .pen:
            return PKInkingTool(.pen, color: currentColor, width: strokeWidth)
        case .highlighter:
            return PKInkingTool(.marker, color: currentColor.withAlphaComponent(0.4), width: strokeWidth * 2)
        case .eraser:
            return PKEraserTool(.vector)
        default:
            return PKInkingTool(.pen, color: currentColor, width: strokeWidth)
        }
    }
}
```

### Shape Drawing (macOS)
```swift
class ShapeTool: DrawingTool {
    var shapeType: ShapeType
    var startPoint: CGPoint?
    
    func drawShape(from start: CGPoint, to end: CGPoint, in context: CGContext) {
        switch shapeType {
        case .arrow:
            drawArrow(from: start, to: end, in: context)
        case .rectangle:
            context.stroke(NSRect(from: start, to: end))
        case .circle:
            let rect = NSRect(from: start, to: end)
            context.strokeEllipse(in: rect)
        }
    }
}
```

### Laser Pointer Mode
```swift
class LaserPointerManager: ObservableObject {
    private var fadeTimer: Timer?
    private var lastPoint: CGPoint = .zero
    
    func showLaser(at point: CGPoint) {
        lastPoint = point
        fadeTimer?.invalidate()
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            self?.laserHidden = true
        }
    }
    
    func drawLaser(in context: CGContext) {
        guard !laserHidden else { return }
        
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor.red.withAlphaComponent(0.8).cgColor,
                                          UIColor.red.withAlphaComponent(0.0).cgColor] as CFArray,
                                  locations: [0, 1])!
        
        context.drawRadialGradient(gradient,
                                   startCenter: lastPoint,
                                   startRadius: 0,
                                   endCenter: lastPoint,
                                   endRadius: 30,
                                   options: [.drawsBeforeStartLocation])
    }
}
```

---

## 3. Interaction Modes

### Mode Toggle System
```swift
enum InteractionMode {
    case annotate  // Clicks draw on canvas
    case passthrough  // Clicks pass through to underlying apps
    
    mutating func toggle() {
        self = (self == .annotate) ? .passthrough : .annotate
    }
}

// macOS: Dynamic click-through control
class OverlayWindowController: NSWindowController {
    func updateClickThrough(_ enabled: Bool) {
        window?.ignoresMouseEvents = enabled
        // Update accessibility settings
        NSAccessibility.ignoreQuickDraw(true)
    }
}

// iPadOS: Gesture-based toggle
extension OverlayView {
    var gestureRecognizers: [UIGestureRecognizer] {
        [
            DoubleTapGesture().onEnded { [self] in
                isPassthrough.toggle()
            }
        ]
    }
}
```

---

## 4. Global Hotkey System (macOS)

```swift
import Carbon

class HotkeyManager {
    static let shared = HotkeyManager()
    private var eventTap: CGEventTap?
    
    func registerHotkeys() {
        // Toggle overlay: Cmd+Shift+O
        registerHotkey(keyCode: kVK_ANSI_O, modifiers: [ .cmd, .shift]) {
            OverlayEngine.shared.toggle()
        }
        
        // Clear canvas: Cmd+Shift+C
        registerHotkey(keyCode: kVK_ANSI_C, modifiers: [ .cmd, .shift]) {
            DrawingManager.shared.clear()
        }
        
        // Undo: Cmd+Shift+Z
        registerHotkey(keyCode: kVK_ANSI_Z, modifiers: [ .cmd, .shift]) {
            DrawingManager.shared.undo()
        }
    }
    
    private func registerHotkey(keyCode: UInt16, modifiers: CGEventFlags, action: @escaping () -> Void) {
        // Carbon Event Manager or NSEvent.addGlobalMonitorForEvents
    }
}
```

---

## 5. Export System

```swift
enum ExportFormat: String, CaseIterable {
    case png = "PNG"
    case pdf = "PDF"
    case svg = "SVG"
}

class ExportManager {
    func captureAnnotatedScreen(format: ExportFormat) -> URL? {
        // Get main screen with annotations
        let annotatedImage = renderAnnotationsToImage()
        
        switch format {
        case .png:
            return savePNG(annotatedImage)
        case .pdf:
            return savePDF(annotatedImage)
        case .svg:
            return saveSVG()
        }
    }
    
    private func renderAnnotationsToImage() -> CGImage {
        // Combine screen capture with annotation layer
        let screenCapture = CGDisplayCreateImage(CGMainDisplayID())!
        let renderer = UIGraphicsImageRenderer(size: screenCapture.size)
        
        return renderer.image { context in
            // Draw screen
            context.cgContext.draw(screenCapture, in: CGRect(origin: .zero, size: screenCapture.size))
            // Draw annotations
            DrawingManager.shared.render(in: context.cgContext)
        }
    }
}
```

---

## 6. Platform-Specific Features

### macOS
- **Global menu bar**: Quick access to tools and settings
- **System Preferences**: Integration for accessibility permissions
- **Shortcuts.app**: Hotkey customization
- **Safari Extension**: Better web annotation

### iPadOS
- **Floating Action Button**: Quick tool access
- **Stage Manager**: Handle window resizing gracefully
- **External Keyboard**: Shortcut support
- **Apple Pencil**: Full pressure sensitivity

---

## 7. Performance Optimations

```swift
// Metal-based rendering for complex scenes
class MetalRenderer {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    
    func render(drawings: [DrawingLayer], to view: MTKView) {
        // Batch rendering for 60fps performance
        // Hardware-accelerated stroke smoothing
    }
}

// Lazy rendering for large canvases
class CanvasManager {
    private var visibleRegion: CGRect = .zero
    
    func requestRender(for region: CGRect) {
        // Only render visible portions
    }
}
```

---

## 8. Data Persistence

```swift
import SwiftData

@Model
class DrawingSession {
    var id: UUID
    var createdAt: Date
    var drawings: [Drawing]
    
    func save() {
        // Auto-save to ~/Library/Application Support/ClearBoard/
    }
}
```

---

## Next Steps

1. Set up project structure in Xcode
2. Implement overlay window/window group
3. Integrate PencilKit (iPad) and custom drawing (macOS)
4. Build export pipeline
5. Test on both platforms
