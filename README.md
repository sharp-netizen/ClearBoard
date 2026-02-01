# ClearBoard

A cross-platform screen annotation utility for macOS and iPadOS. Draw, annotate, and explain content over any running application in real-time.

## Features

- **Transparent Overlay Engine** - Global overlay with minimal latency
- **Drawing Toolkit** - Pens, shapes, arrows, and laser pointer
- **Shape Tools** - Professional arrows, rectangles, and circles
- **Laser Pointer** - Follows cursor with smooth fade-out animation
- **Multi-color Palette** - Full color picker with quick-access colors
- **Pressure Sensitivity** - Apple Pencil support on iPad
- **Interaction Modes** - Toggle between drawing and passthrough
- **Export** - Save as PNG, PDF, or SVG
- **Undo/Redo** - Full history support
- **Global Hotkeys** (macOS) - Quick toggle and tool access

## Requirements

- **macOS**: 14.0+ (Sonoma and later)
- **iPadOS**: 17.0+ (iPadOS 17 and later)
- **Xcode**: 15.0+
- **Swift**: 5.9+

## Installation

### From Source

```bash
# Clone the repository
git clone https://github.com/yourusername/ClearBoard.git
cd ClearBoard

# Generate Xcode project
brew install xcodegen
xcodegen generate

# Build and run
open ClearBoard.xcodeproj
```

### App Store (Coming Soon)

ClearBoard will be available on the Mac App Store and iPad App Store.

## Usage

### macOS

| Action | Keyboard Shortcut |
|--------|-------------------|
| Toggle Overlay | ⌘⇧O |
| Passthrough Mode | ⌘⇧P |
| Clear Canvas | ⌘⇧C |
| Undo | ⌘⇧Z |
| Redo | ⌘⇧⇪Z |
| Export | ⌘⇧E |

### iPadOS

- **Tap FAB**: Show/hide tool palette
- **Long-press FAB**: Quick toggle overlay
- **Two-finger swipe down**: Show/hide toolbar
- **Apple Pencil**: Pressure-sensitive drawing

## Architecture

```
ClearBoard/
├── Sources/
│   ├── App/
│   │   ├── ClearBoardApp.swift
│   │   └── SettingsManager.swift
│   ├── Drawing/
│   │   ├── DrawingManager.swift
│   │   └── DrawingCanvasView.swift
│   ├── Overlay/
│   │   ├── OverlayEngine.swift
│   │   └── HotkeyManager.swift
│   ├── Export/
│   │   └── ExportManager.swift
│   └── Views/
│       ├── macOS/
│       │   └── OverlayToolbarView.swift
│       └── iPadOS/
│           └── OverlayView.swift
├── Resources/
├── ARCHITECTURE.md
└── UX_DESIGN.md
```

## Key Technologies

- **SwiftUI** - Modern declarative UI framework
- **PencilKit** - Apple Pencil integration on iPadOS
- **Core Graphics** - High-performance 2D rendering
- **Carbon** - Global hotkey support (macOS)
- **SwiftData** - Persistent settings storage

## Permissions

ClearBoard requires the following permissions:

- **Screen Recording** (macOS) - To capture the screen for export
- **Accessibility** (macOS) - To enable global hotkeys
- **Apple Pencil** (iPadOS) - For pressure-sensitive drawing

## Development

### Setting Up Development Environment

```bash
# Install XcodeGen
brew install xcodegen

# Generate project
xcodegen generate

# Open in Xcode
open ClearBoard.xcodeproj
```

### Running Tests

```bash
xcodebuild test -project ClearBoard.xcodeproj -scheme ClearBoard -destination 'platform=macOS'
```

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [PencilKit](https://developer.apple.com/documentation/pencilkit) - Apple's drawing framework
- [SwiftUI](https://developer.apple.com/documentation/swiftui) - Apple's modern UI framework
- Icons from [SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols)

---

Built with ❤️ for the Apple ecosystem
