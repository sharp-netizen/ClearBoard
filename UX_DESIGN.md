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
    
    // Drawing palette
    static let defaultPalette: [Color] = [
        .red, .orange, .yellow, .green, 
        .blue, .purple, .pink, .white, .black
    ]
    
    // Stroke width indicator
    static let strokePreview = Color.primary.opacity(0.3)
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
    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
```

---

## macOS UI Layout

### Glassmorphism Floating Toolbar
```
┌─────────────────────────────────────────────────────┐
│  ⋮⋮⋮  ClearBoard                          [▼]      │  ← Draggable header
├─────────────────────────────────────────────────────┤  (drag from any part)
│                                                      │
│  [✏️]  [🖊️]  [▢]  [↔]  [→]                          │
│    Pen   Marker  Eraser  Shape  Select               │
│                                                      │
│  ─────────────────────────────────────────────      │
│                                                      │
│  Colors                                [🎨]         │  ← Color picker toggle
│  ● Red        ● Orange                               │
│  ● Yellow     ● Green                                │
│  ● Blue       ● Purple                               │
│  ● Pink       ● White                                │
│  ○ Custom (shows system ColorPicker)                 │
│                                                      │
│  [Passthrough]       ↔      [🗑️]                     │
│                                                      │
└─────────────────────────────────────────────────────┘

Features:
- Position: Top-right by default, draggable anywhere
- Draggable from entire header area (not just grip)
- Vertical color grid (2 columns × 4 rows)
- Color names displayed next to each swatch
- System ColorPicker (press palette button)
- Frosted glass background (hudWindow material)
- 20pt rounded corners, smooth expand/collapse
- 48px collapsed, 280px expanded width
```

### Draggable Window Implementation
```swift
// Custom NSWindow with isMovableByWindowBackground = true
final class ClearBoardToolbarWindow: NSWindow {
    override func mouseDown(with event: NSEvent) {
        // Detect if click is in header area
        let isInHeader = pointInContentView.y > headerHeight
        
        if isInHeader {
            isDragging = true
            // Window will follow mouse drag
        }
    }
}

// Or use SwiftUI with notification-based window movement
.gesture(
    DragGesture()
        .onChanged { value in
            // Post notification to move window
            NotificationCenter.default.post(
                name: .moveToolbarWindow,
                userInfo: ["delta": value.translation]
            )
        }
)
```

### Enhanced Color Display
```
┌────────────────────────────────────┐
│ Colors  [🎨]                       │  ← Toggle color picker
├────────────────────────────────────┤
│ ● Red        ● Orange              │
│ ● Yellow     ● Green               │
│ ● Blue       ● Purple              │
│ ● Pink       ● White               │
├────────────────────────────────────┤
│ ○ Custom Color Picker              │
│ ┌──────────────────────────────┐   │
│ │    [Color Picker UI Here]    │   │  ← SwiftUI ColorPicker
│ └──────────────────────────────┘   │
└────────────────────────────────────┘

Color Selection:
- Tap preset color → immediate selection
- Click palette icon → show/hide ColorPicker
- ColorPicker uses system native interface
- Custom color shows as "Custom" with swatch
```

### Passthrough Mode

Passthrough mode allows the overlay window to accept clicks, letting you interact with underlying applications without closing ClearBoard.

```swift
// Passthrough toggle in toolbar
PassthroughToggle(isOn: $isPassthrough)

// Implementation
struct PassthroughToggle: View {
    @Binding var isOn: Bool
    
    var body: some View {
        Button(action: { 
            withAnimation { isOn.toggle() }
            // Toggle window level and ignoresMouseEvents
            overlayWindow.ignoresMouseEvents = !isOn
            overlayWindow.level = isOn ? .normal : .screenSaver
        }) {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "hand.tap.fill" : "hand.tap")
                    .font(.system(size: 11))
                Text("Passthrough")
                    .font(.system(size: 9, weight: .medium))
            }
            .padding(.horizontal, 10, vertical: 6)
            .background(Capsule().fill(isOn ? Color.accentColor : Color.white.opacity(0.1)))
        }
    }
}
```

**Behavior:**
- When enabled: Window ignores mouse events, clicks pass through to underlying apps
- Visual indicator: Toggle button turns blue with filled hand icon
- Keyboard shortcut: ⌘⇧P to toggle
- Works with toolbar still visible for quick toggle back

---

## Menu Bar Integration
```
┌─────────────────────────────────────────────────────┐
│🍎|ClearBoard  File  Edit  View  Tools  Window  Help │
├─────────────────────────────────────────────────────┤
│                                                      │
│  [📍] ClearBoard Active                              │
│  ───────────────────────                            │
│  ✏️  Draw         ⌘⇧O Toggle                        │
│  👆  Passthrough  ⌘⇧P Toggle                        │
│  ───────────────────────                            │
│  🧹  Clear All    ⌘⇧C                              │
│  ↩️  Undo         ⌘⇧Z                              │
│  ↪️  Redo         ⌘⇧⇪Z                             │
│  ───────────────────────                            │
│  📷  Export...                                      │
│  ⚙️  Preferences...                                 │
└─────────────────────────────────────────────────────┘
```

### Floating Toolbar (Collapsible)
```
┌─────────────┐
│  [✏️ ▼]      │  Current tool + dropdown
├─────────────┤
│  [⬛ ▼]      │  Color picker
├─────────────┤
│  ●━━━●      │  Stroke width slider
├─────────────┤
│  [⟲]        │  Undo/Redo
├─────────────┤
│  [✓]        │  Done/Exit
└─────────────┘
```

### Color Picker UI
- System color picker with quick-access palette
- Opacity slider integrated into color well
- Recent colors section

---

### Passthrough Mode

Passthrough mode allows the overlay window to accept clicks, letting you interact with underlying applications without closing ClearBoard.

```swift
// Passthrough toggle in toolbar
PassthroughToggle(isOn: $isPassthrough)

// Implementation
struct PassthroughToggle: View {
    @Binding var isOn: Bool
    
    var body: some View {
        Button(action: { 
            withAnimation { isOn.toggle() }
            // Toggle window level and ignoresMouseEvents
            overlayWindow.ignoresMouseEvents = !isOn
            overlayWindow.level = isOn ? .normal : .screenSaver
        }) {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "hand.tap.fill" : "hand.tap")
                    .font(.system(size: 12))
                Text("Passthrough")
                    .font(.system(size: 10, weight: .medium))
            }
            .padding(.horizontal, 10, vertical: 6)
            .background(Capsule().fill(isOn ? Color.accentColor : Color.white.opacity(0.1)))
        }
    }
}
```

**Behavior:**
- When enabled: Window ignores mouse events, clicks pass through to underlying apps
- Visual indicator: Toggle button turns blue with filled hand icon
- Keyboard shortcut: ⌘⇧P to toggle
- Works with toolbar still visible for quick toggle back

---

## iPadOS UI Layout

### Floating Action Button (FAB)
```
┌─────────────────────────────┐
│                             │
│              ○              │  Main FAB
│            ╱   ╲            │  - Tap: Show tools
│           ╱     ╲           │  - Long press: Quick toggle
│          ╱       ╲          │
│         ●─────────●         │
│        ╱           ╲        │
│       ╱  ＋        ╲       │
│      ╱             ╲      │
│     ╱               ╲     │
│    ●─────────────────●    │
│    │   Tool Palette  │    │
│    ├─────────────────┤    │
│    │ ✏️  🖊️  📐  🔴  │    │
│    ├─────────────────┤    │
│    │  Stroke  ◐════  │    │
│    ├─────────────────┤    │
│    │ 🔄  ↩️  🧹  📷  │    │
│    └─────────────────┘    │
└─────────────────────────────┘
```

### Gesture Controls
| Gesture | Action |
|---------|--------|
| Double-tap FAB | Toggle passthrough mode |
| Two-finger swipe down | Show/hide toolbar |
| Pinch | Zoom canvas |
| Long-press drawing | Context menu (color, stroke) |

---

## Tool Designs

### Pen Tool
- **Icon**: Pencil (SF Symbols: `pencil`)
- **Visual feedback**: Subtle glow while drawing
- **Pressure curve**: Linear by default, customizable

### Shape Tools
```
┌──────────────────────────────────────┐
│ Shape Preview (live while dragging)  │
│                                      │
│  ┌────────────────────────────────┐  │
│  │           [   Shape   ]        │  │
│  │           [   Preview ]        │  │
│  │                                │  │
│  └────────────────────────────────┘  │
│                                      │
│  Hold ⌥ (Mac) / Option (iPad)        │
│  → Snap to grid                       │
│                                      │
│  Hold ⇧ (Mac) / Shift (iPad)         │
│  → Proportional shape (square/circle) │
└──────────────────────────────────────┘
```

### Laser Pointer
- **Behavior**: Follows cursor/finger with 50px glow radius
- **Fade**: Smooth 2-second fade out
- **Visual**: Red dot with animated pulse effect
- **Sound**: Optional click sound (off by default)

---

## Accessibility

### VoiceOver Support
```swift
// Each interactive element must have proper accessibility
Button(action: toggleTool) {
    Image(systemName: "pencil")
}
.accessibilityLabel("Pen tool")
.accessibilityHint("Double-tap to select pen tool")
.accessibilityAddTraits(.allowsButton)
```

### Contrast Requirements
- **Stroke on light backgrounds**: Minimum 2:1 contrast ratio
- **Stroke on dark backgrounds**: Minimum 3:1 contrast ratio
- **UI controls**: Follow WCAG 2.1 AA standards

### Motor Accessibility
- **All gestures have keyboard equivalents**
- **Toggle switch for passthrough** (macOS)
- **Minimal fine motor requirements** (large touch targets)

---

## Animation Guidelines

### Tool Selection
```swift
// Smooth scale animation
toolButton.scaleEffect(isSelected ? 1.1 : 1.0)
.animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
```

### Stroke Drawing
- **Real-time rendering** at 60fps minimum
- **Smooth bezier interpolation** for pressure data
- **Optimized path smoothing** to reduce jitter

### Mode Transitions
```swift
// Crossfade between annotate/passthrough
CanvasView()
    .opacity(isPassthrough ? 0.01 : 1.0)
    .animation(.easeInOut(duration: 0.2), value: isPassthrough)
```

---

## Responsive Behavior

### macOS
- **Toolbar collapses** when not in use
- **Menu bar always accessible** (⌘+M shows toolbar)
- **Hotkeys work regardless of focus**

### iPadOS
- **Stage Manager**: Adapts to window size
- **Split View**: Overlay remains topmost
- **Rotation**: Canvas updates instantly

---

## Export Flow

```
┌─────────────────────────────────────────────────┐
│              Export Panel                        │
├─────────────────────────────────────────────────┤
│  Format:  ○ PNG    ● PDF    ○ SVG               │
│          ┌───────────────────────┐              │
│  │Preview│                       │              │
│  │       │                       │              │
│  │       │   (Live Preview)      │              │
│  │       │                       │              │
│  │       │                       │              │
│  └───────────────────────────────┘              │
│  ┌───────────────────────────────────────┐      │
│  │ Resolution: Auto ▼                    │      │
│  │ Background: Transparent ○ White ○     │      │
│  └───────────────────────────────────────┘      │
│                        [Cancel]  [Export]       │
└─────────────────────────────────────────────────┘
```

---

## File Structure
```
ClearBoard/
├── ClearBoard/
│   ├── App/
│   │   ├── ClearBoardApp.swift
│   │   └── AppDelegate.swift
│   ├── Views/
│   │   ├── macOS/
│   │   │   ├── OverlayWindow.swift
│   │   │   ├── ToolbarWindow.swift    // NEW: Draggable NSWindow wrapper
│   │   │   ├── ToolbarView.swift      // SwiftUI toolbar view
│   │   │   ├── ToolButtonView.swift   // Tool button component
│   │   │   ├── ColorSwatchView.swift  // Color swatch component
│   │   │   └── MenuBarManager.swift
│   │   └── iPadOS/
│   │       ├── OverlayView.swift
│   │       ├── FloatingActionButton.swift
│   │       └── ToolPaletteView.swift
│   ├── Drawing/
│   │   ├── DrawingCanvas.swift
│   │   ├── DrawingManager.swift
│   │   ├── Tool.swift
│   │   └── ShapeTool.swift
│   ├── Overlay/
│   │   ├── OverlayEngine.swift
│   │   ├── HotkeyManager.swift
│   │   └── PassthroughController.swift
│   └── Export/
│       ├── ExportManager.swift
│       └── ScreenCapture.swift
├── ClearBoardTests/
├── ClearBoardUITests/
└── Resources/
    └── Assets.xcassets/
```
