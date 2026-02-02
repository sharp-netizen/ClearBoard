# ClearBoard - UX/UI Design Guidelines

## Design Philosophy
ClearBoard follows Apple's Human Interface Guidelines while providing:
- **Minimal visual footprint**: The UI should never distract from the content being annotated
- **Immediate accessibility**: Tools appear when needed, disappear when not
- **Platform consistency**: Familiar patterns on both macOS and iPadOS
- **Glassmorphism aesthetic**: Translucent, frosted-glass toolbar that blends with the desktop

---

## Visual Language

### Color Palette
```swift
struct ClearBoardColors {
    // Primary interface colors
    static let primary = Color.accentColor  // System blue by default
    static let toolbarBackground = Color(white: 0.1, opacity: 0.85)
    static let panelBackground = Color(white: 0.15, opacity: 0.95)
    
    // Drawing palette (8 colors)
    static let defaultPalette: [Color] = [
        .red, .orange, .yellow, .green,
        .blue, .purple, .pink, .white
    ]
}
```

### Typography
- **Tool labels**: SF Pro, 11pt, medium weight
- **Status text**: SF Pro, 13pt, regular
- **Button icons**: SF Symbols, 18-24pt

### Glassmorphism Effects
```swift
// Frosted glass toolbar appearance
VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    .shadow(color: .black.opacity(0.3), radius: 15, x: 0, y: 10)
```

---

## macOS UI Layout

### Glassmorphism Floating Toolbar

```
┌─────────────────────────────────────────────────────┐
│  ClearBoard                                   ⋯    │  ← Draggable header
├─────────────────────────────────────────────────────┤
│                                                      │
│  [✏️ Pen]  [🖊️ Marker]  [🧹 Eraser]                 │
│  [↗ Arrow] [▢ Rect]  [⭕ Circle]  [🔴 Laser]        │
│                                                      │
├─────────────────────────────────────────────────────┤
│  Colors                             [🎨]            │
│  ● Red      ● Orange    ● Yellow    ● Green         │
│  ● Blue     ● Purple    ● Pink      ● White         │
│  ○ Custom (system ColorPicker)                        │
├─────────────────────────────────────────────────────┤
│  [Passthrough ●]           ↔      [Clear]           │
│                                                      │
└─────────────────────────────────────────────────────┘

Features:
- Position: Top-right by default, draggable anywhere
- Draggable from entire header area
- Vertical color grid (2 columns × 4 rows)
- Color names displayed next to each swatch
- System ColorPicker (press palette button)
- Frosted glass background (hudWindow material)
- 20pt rounded corners, smooth expand/collapse
- 48px collapsed, 280px expanded width
```

### Toolbar Implementation (ToolbarView.swift)
```swift
struct ToolbarView: View {
    @StateObject private var drawingManager = DrawingManager.shared
    @StateObject private var passthrough = PassthroughController.shared
    @State private var isExpanded = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header (draggable)
            HStack {
                Image(systemName: "square.and.pencil")
                    .foregroundColor(.accentColor)
                Text("ClearBoard")
                    .font(.headline)
                Spacer()
                Button(action: { isExpanded.toggle() }) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(white: 0.1, opacity: 0.8))
            
            if isExpanded {
                // Tool grid
                ToolGridView()
                
                Divider()
                    .padding(.horizontal, 8)
                
                // Color grid
                ColorGridView()
                
                Divider()
                    .padding(.horizontal, 8)
                
                // Passthrough toggle
                PassthroughToggle()
                    .padding(8)
            }
        }
        .frame(width: isExpanded ? 280 : 48)
        .background(VisualEffectView(material: .hudWindow))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
```

### Tool Selection
```swift
struct ToolButtonView: View {
    let tool: ToolType
    @Binding var selectedTool: ToolType
    
    var body: some View {
        Button(action: { selectedTool = tool }) {
            VStack(spacing: 4) {
                Image(systemName: tool.iconName)
                    .font(.system(size: 16))
                Text(tool.rawValue)
                    .font(.system(size: 9))
            }
            .frame(width: 44, height: 44)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selectedTool == tool ? Color.accentColor.opacity(0.3) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}

extension ToolType {
    var iconName: String {
        switch self {
        case .pen: return "pencil"
        case .marker: return "highlighter"
        case .eraser: return "eraser"
        case .arrow: return "arrow.right"
        case .rectangle: return "rectangle"
        case .circle: return "circle"
        case .laser: return "dot.radiowaves.right"
        }
    }
}
```

### Color Selection
```swift
struct ColorSwatchView: View {
    let color: Color
    @Binding var selectedColor: Color
    
    var body: some View {
        Button(action: { selectedColor = color }) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 14, height: 14)
                    .overlay(
                        Circle()
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                Text(colorName)
                    .font(.system(size: 10))
                    .foregroundColor(.primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(selectedColor == color ? Color.accentColor.opacity(0.2) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
    
    var colorName: String {
        switch color {
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .pink: return "Pink"
        case .white: return "White"
        default: return "Custom"
        }
    }
}
```

### Passthrough Mode

Passthrough mode allows the overlay window to accept clicks, letting you interact with underlying applications without closing ClearBoard.

```swift
struct PassthroughToggle: View {
    @ObservedObject var passthrough: PassthroughController
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: passthrough.isPassthroughEnabled ? "hand.tap.fill" : "hand.tap")
                .font(.system(size: 12))
            Text("Passthrough")
                .font(.system(size: 10, weight: .medium))
            Spacer()
            Toggle("", isOn: $passthrough.isPassthroughEnabled)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(passthrough.isPassthroughEnabled ? Color.accentColor : Color.white.opacity(0.1))
        )
        .onChange(of: passthrough.isPassthroughEnabled) { _, newValue in
            // Toggle window level and ignoresMouseEvents
            OverlayEngine.shared.overlayWindow.ignoresMouseEvents = newValue
            OverlayEngine.shared.overlayWindow.level = newValue ? .normal : .screenSaver
        }
    }
}
```

**Behavior:**
- When enabled: Window ignores mouse events, clicks pass through to underlying apps
- Visual indicator: Toggle button fills with accent color
- Keyboard shortcut: ⌘⇧P to toggle
- Works with toolbar still visible for quick toggle back

---

## Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| ⌘⇧O | Toggle overlay visibility |
| ⌘⇧P | Toggle passthrough mode |
| ⌘⇧C | Clear all annotations |
| ⌘⇧Z | Undo last stroke |

---

## iPadOS UI Layout

### PencilKit Integration
```swift
struct OverlayView: View {
    @StateObject private var drawingManager = DrawingManager()
    @State private var canvasView = PKCanvasView()
    @State private var isPassthrough = false
    
    var body: some View {
        ZStack {
            // Drawing canvas
            PKCanvasViewRepresentable(canvasView: $canvasView)
                .allowsHitTesting(!isPassthrough)
            
            // Floating toolbar
            ToolbarView()
                .position(x: 80, y: UIScreen.main.bounds.height - 100)
        }
    }
}

struct PKCanvasViewRepresentable: UIViewRepresentable {
    @Binding var canvasView: PKCanvasView
    
    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .blue, width: 3)
        canvas.showsVerticalScrollIndicator = false
        canvas.showsHorizontalScrollIndicator = false
        return canvas
    }
    
    func updateUIView(_ uiView: PKCanvasView, context: Context) {}
}
```

---

## Drawing Tools

### Pen Tool
- **Icon**: `pencil` (SF Symbols)
- **Behavior**: Direct drawing with smooth strokes
- **Pressure**: Optional pressure sensitivity (PencilKit on iPadOS)

### Marker Tool
- **Icon**: `highlighter`
- **Behavior**: Semi-transparent strokes (40% opacity)
- **Width**: 2x pen width

### Eraser Tool
- **Icon**: `eraser`
- **Behavior**: Removes annotations at stroke location

### Shape Tools (Arrow, Rectangle, Circle)
- **Behavior**: Drag to create shape with live preview
- **Modifier keys**:
  - Hold ⌥: Snap to grid
  - Hold ⇧: Proportional shape (square/circle)

### Laser Pointer
- **Icon**: `dot.radiowaves.right`
- **Behavior**: Red glowing dot that follows cursor
- **Fade**: Smooth 2-second fade out animation

---

## Accessibility

### VoiceOver Support
```swift
Button(action: selectTool) {
    Image(systemName: "pencil")
}
.accessibilityLabel("Pen tool")
.accessibilityHint("Double-tap to select pen tool")
.accessibilityAddTraits(.isButton)
```

### Contrast Requirements
- **Stroke on light backgrounds**: Minimum 2:1 contrast ratio
- **Stroke on dark backgrounds**: Minimum 3:1 contrast ratio
- **UI controls**: Follow WCAG 2.1 AA standards

---

## Animation Guidelines

### Tool Selection
```swift
toolButton
    .scaleEffect(isSelected ? 1.1 : 1.0)
    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
```

### Mode Transitions
```swift
CanvasView()
    .opacity(isPassthrough ? 0.01 : 1.0)
    .animation(.easeInOut(duration: 0.2), value: isPassthrough)
```

---

## File Structure (Reference)
```
ClearBoard/
├── ClearBoard/
│   ├── App/
│   │   ├── ClearBoardApp.swift
│   │   └── SettingsManager.swift
│   ├── Drawing/
│   │   ├── DrawingCanvasView.swift
│   │   └── DrawingManager.swift
│   ├── Export/
│   │   └── ExportManager.swift
│   ├── Overlay/
│   │   ├── OverlayEngine.swift
│   │   ├── HotkeyManager.swift
│   │   └── PassthroughController.swift
│   ├── Views/
│   │   ├── macOS/
│   │   │   └── ToolbarView.swift
│   │   └── iPadOS/
│   │       └── OverlayView.swift
│   └── Resources/
│       └── Assets.xcassets/
├── ClearBoard.xcodeproj/
└── Resources/
    └── iPadOS-Info.plist
```
