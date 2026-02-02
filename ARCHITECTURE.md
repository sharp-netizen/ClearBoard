# ClearBoard - Technical Architecture Document

## Overview
ClearBoard is a cross-platform screen annotation utility for macOS (14+) and iPadOS (17+) that provides a transparent, global overlay for real-time drawing and annotation over any application.

## Target Platforms
- **macOS 14+** (Sonoma and later) - Uses SwiftUI + AppKit for optimal window management
- **iPadOS 17+** - Uses SwiftUI + PencilKit for pressure-sensitive drawing

## Project Structure
```
ClearBoard/
├── ClearBoard/
│   ├── App/
│   │   ├── ClearBoardApp.swift      # Main app entry point
│   │   └── SettingsManager.swift    # User preferences persistence
│   ├── Drawing/
│   │   ├── DrawingCanvasView.swift  # Core drawing canvas (macOS)
│   │   └── DrawingManager.swift     # Drawing state and tool management
│   ├── Export/
│   │   └── ExportManager.swift      # PNG/PDF/SVG export
│   ├── Overlay/
│   │   ├── OverlayEngine.swift      # Overlay window lifecycle
│   │   ├── HotkeyManager.swift      # Global hotkey registration (Carbon)
│   │   └── PassthroughController.swift  # Click-through toggle
│   ├── Views/
│   │   ├── macOS/
│   │   │   └── ToolbarView.swift    # Glassmorphism toolbar UI
│   │   └── iPadOS/
│   │       └── OverlayView.swift    # iPadOS overlay with PencilKit
│   └── Resources/
│       └── Assets.xcassets/
├── ClearBoard.xcodeproj/
└── Resources/
    └── iPadOS-Info.plist
```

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
│  │  • SettingsManager  • HotkeyManager  • Passthrough│ │
│  └───────────────────────────────────────────────────┘ │
│  ┌───────────────────────────────────────────────────┐ │
│  │              Platform Layer                        │ │
│  │  macOS: NSWindow + ToolbarView (SwiftUI)          │ │
│  │  iPadOS: UIWindow + PencilKit                     │ │
│  └───────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────┘
```

---

## 1. Overlay Engine

### Core: OverlayEngine.swift
```swift
class OverlayEngine: ObservableObject {
    static let shared = OverlayEngine()
    @Published var isVisible = false
    
    func createOverlayWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.ignoresMouseEvents = false
        return window
    }
    
    func toggle() {
        isVisible.toggle()
        // Show/hide overlay window
    }
}
```

### Toolbar Integration
```swift
extension OverlayEngine {
    func createToolbarWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 360),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        
        // Set SwiftUI toolbar content
        let toolbarView = ToolbarView()
        window.contentView?.addSubview(NSHostingView(rootView: toolbarView))
        
        return window
    }
}
```

### Passthrough Mode: PassthroughController.swift
```swift
class PassthroughController: ObservableObject {
    static let shared = PassthroughController()
    @Published var isPassthroughEnabled = false
    
    func togglePassthrough(for window: NSWindow) {
        isPassthroughEnabled.toggle()
        window.ignoresMouseEvents = isPassthroughEnabled
        window.level = isPassthroughEnabled ? .normal : .screenSaver
    }
}
```

### Key Considerations
- **Window Level**: Use `.screenSaver` for topmost overlay
- **Collection Behavior**: `.canJoinAllSpaces`, `.stationary`, `.ignoresMinimize`
- **Click-through**: Toggled via `ignoresMouseEvents` property
- **Toolbar**: Separate NSWindow with SwiftUI ToolbarView

---

## 2. Drawing Toolkit

### DrawingCanvasView.swift (macOS)
```swift
struct DrawingCanvasView: NSViewRepresentable {
    @Binding var lines: [Line]
    @Binding var currentTool: ToolType
    @Binding var selectedColor: Color
    @Binding var strokeWidth: CGFloat
    
    func makeNSView(context: Context) -> NSView {
        let canvasView = DrawingCanvasNSView()
        canvasView.onDraw = { context in
            self.draw(in: context)
        }
        return canvasView
    }
    
    private func draw(in context: CGContext) {
        for line in lines where line.tool == currentTool {
            let path = CGMutablePath()
            path.move(to: line.points.first ?? .zero)
            for point in line.points {
                path.addLine(to: point)
            }
            context.setStrokeColor(selectedColor.cgColor)
            context.setLineWidth(strokeWidth)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addPath(path)
            context.strokePath()
        }
    }
}
```

### DrawingManager.swift
```swift
class DrawingManager: ObservableObject {
    @Published var lines: [Line] = []
    @Published var currentTool: ToolType = .pen
    @Published var selectedColor: Color = .red
    @Published var strokeWidth: CGFloat = 3.0
    
    func addLine(_ line: Line) {
        lines.append(line)
    }
    
    func undo() {
        lines.removeLast()
    }
    
    func clear() {
        lines.removeAll()
    }
}
```

### Tool Types
```swift
enum ToolType: String, CaseIterable {
    case pen = "Pen"
    case marker = "Marker"
    case eraser = "Eraser"
    case arrow = "Arrow"
    case rectangle = "Rectangle"
    case circle = "Circle"
    case laser = "Laser"
}
```

---

## 3. Global Hotkey System (macOS)

### HotkeyManager.swift
```swift
import Carbon

class HotkeyManager {
    static let shared = HotkeyManager()
    
    func registerHotkeys() {
        // Toggle overlay: Cmd+Shift+O
        registerHotkey(keyCode: kVK_ANSI_O, modifiers: [.cmd, .shift]) {
            OverlayEngine.shared.toggle()
        }
        
        // Toggle passthrough: Cmd+Shift+P
        registerHotkey(keyCode: kVK_ANSI_P, modifiers: [.cmd, .shift]) {
            PassthroughController.shared.togglePassthrough(
                for: OverlayEngine.shared.overlayWindow
            )
        }
        
        // Clear canvas: Cmd+Shift+C
        registerHotkey(keyCode: kVK_ANSI_C, modifiers: [.cmd, .shift]) {
            DrawingManager.shared.clear()
        }
        
        // Undo: Cmd+Shift+Z
        registerHotkey(keyCode: kVK_ANSI_Z, modifiers: [.cmd, .shift]) {
            DrawingManager.shared.undo()
        }
    }
    
    private func registerHotkey(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, action: @escaping () -> Void) {
        // Carbon event tap implementation
    }
}
```

---

## 4. Toolbar UI (macOS)

### ToolbarView.swift
```swift
struct ToolbarView: View {
    @StateObject private var drawingManager = DrawingManager.shared
    @StateObject private var passthrough = PassthroughController.shared
    @State private var isExpanded = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Draggable header
            HStack {
                Text("ClearBoard")
                    .font(.headline)
                Spacer()
                Button(action: { isExpanded.toggle() }) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                }
            }
            .padding()
            .background(Color(white: 0.1, opacity: 0.8))
            
            if isExpanded {
                // Tools
                ToolGrid()
                
                // Colors
                ColorGrid()
                
                // Passthrough toggle
                PassthroughToggle()
            }
        }
        .frame(width: isExpanded ? 280 : 48)
        .background(
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .clipShape(RoundedRectangle(cornerRadius: 20))
        )
    }
}
```

---

## 5. iPadOS Support

### OverlayView.swift (iPadOS)
```swift
import PencilKit

struct OverlayView: View {
    @StateObject private var drawingManager = DrawingManager()
    @State private var canvasView = PKCanvasView()
    @State private var isPassthrough = false
    
    var body: some View {
        ZStack {
            // PencilKit canvas
            CanvasView(drawing: $drawingManager.currentDrawing)
                .allowsHitTesting(!isPassthrough)
            
            // Floating toolbar
            ToolbarView()
                .position(x: 100, y: UIScreen.main.bounds.height - 100)
        }
    }
}
```

---

## 6. Export System

### ExportManager.swift
```swift
class ExportManager {
    func exportAsPNG(drawing: [Line], size: CGSize) -> URL? {
        // Render lines to image and save as PNG
    }
    
    func exportAsPDF(drawing: [Line], size: CGSize) -> URL? {
        // Create PDF document with vector drawings
    }
}
```

---

## 7. Settings Persistence

### SettingsManager.swift
```swift
class SettingsManager {
    static let shared = SettingsManager()
    private let defaults = UserDefaults.standard
    
    var selectedColor: Color {
        get { Color(encoded: defaults.colorForKey("selectedColor")) }
        set { defaults.set(newValue.encoded, forKey: "selectedColor") }
    }
    
    var strokeWidth: CGFloat {
        get { defaults.double(forKey: "strokeWidth") }
        set { defaults.set(newValue, forKey: "strokeWidth") }
    }
}
```

---

## Next Steps

1. Complete shape drawing (arrow, rectangle, circle) in DrawingCanvasView
2. Implement export pipeline (PNG, PDF, SVG)
3. Add PencilKit integration for iPadOS
4. Implement laser pointer with fade animation
5. Add undo/redo with PKCanvasView.undoManager
