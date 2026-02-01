import SwiftUI

// MARK: - Overlay Toolbar Controller (macOS)
final class OverlayToolbarController: NSViewController {
    private var toolbarView: NSView!
    private let drawingManager = DrawingManager.shared
    private let overlayEngine = OverlayEngine.shared
    
    override func loadView() {
        toolbarView = NSView()
        view = toolbarView
        view.translatesAutoresizingMaskIntoConstraints = false
        
        setupToolbar()
    }
    
    private func setupToolbar() {
        let toolbarSwiftUIView = OverlayToolbarView()
            .environmentObject(DrawingManager.shared)
            .environmentObject(OverlayEngine.shared)
            .environmentObject(ExportManager.shared)
        
        let hostingView = NSHostingView(rootView: toolbarSwiftUIView)
        self.view.addSubview(hostingView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: self.view.topAnchor),
            hostingView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            hostingView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        ])
    }
}

// MARK: - Overlay Toolbar View
struct OverlayToolbarView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @EnvironmentObject var overlayEngine: OverlayEngine
    @StateObject private var exportManager = ExportManager.shared
    
    @State private var showingExportPanel = false
    @State private var showingClearConfirmation = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Current tool
            ToolSelector()
            
            Divider()
                .frame(height: 24)
            
            // Color picker
            ColorPickerButton()
            
            Divider()
                .frame(height: 24)
            
            // Stroke width
            StrokeWidthSlider()
            
            Divider()
                .frame(height: 24)
            
            // Undo/Redo
            UndoRedoButtons()
            
            Divider()
                .frame(height: 24)
            
            // Passthrough toggle
            PassthroughButton()
            
            Divider()
                .frame(height: 24)
            
            // Clear button
            Button(action: { showingClearConfirmation = true }) {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .help("Clear All")
            .confirmationDialog("Clear All Drawings?", isPresented: $showingClearConfirmation) {
                Button("Clear", role: .destructive) {
                    drawingManager.clear()
                }
                Button("Cancel", role: .cancel) {}
            }
            
            Divider()
                .frame(height: 24)
            
            // Export button
            Button(action: { showingExportPanel = true }) {
                Image(systemName: "square.and.arrow.down")
            }
            .buttonStyle(.plain)
            .help("Export")
            .sheet(isPresented: $showingExportPanel) {
                ExportPanelView()
            }
            
            Divider()
                .frame(height: 24)
            
            // Close button
            Button(action: { overlayEngine.deactivate() }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Close Overlay")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 10)
    }
}

// MARK: - Tool Selector
struct ToolSelector: View {
    @EnvironmentObject var drawingManager: DrawingManager
    
    var body: some View {
        Menu {
            ForEach(ToolType.allCases) { tool in
                Button(action: { drawingManager.currentTool = tool }) {
                    Label(tool.displayName, systemImage: tool.icon)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: drawingManager.currentTool.icon)
                    .font(.system(size: 16, weight: .medium))
                Text(drawingManager.currentTool.displayName)
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 10))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .menuStyle(.borderlessButton)
    }
}

// MARK: - Color Picker Button
struct ColorPickerButton: View {
    @EnvironmentObject var drawingManager: DrawingManager
    
    private let palette: [Color] = [
        .red, .orange, .yellow, .green,
        .blue, .purple, .pink, .white, .black
    ]
    
    var body: some View {
        Menu {
            // System color picker
            ColorPicker("Custom Color", selection: $customColor)
                .padding(.horizontal)
            
            Divider()
            
            // Quick palette
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(palette, id: \.self) { color in
                    Button(action: { selectColor(color) }) {
                        Circle()
                            .fill(color)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary.opacity(0.2), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
        } label: {
            Circle()
                .fill(Color(drawingManager.strokeSettings.color))
                .frame(width: 24, height: 24)
                .overlay(
                    Circle()
                        .stroke(Color.primary.opacity(0.3), lineWidth: 1)
                )
        }
        .menuStyle(.borderlessButton)
    }
    
    @State private var customColor: Color = .blue
    
    private func selectColor(_ color: Color) {
        drawingManager.strokeSettings.color = NSColor(color).cgColor
    }
}

// MARK: - Stroke Width Slider
struct StrokeWidthSlider: View {
    @EnvironmentObject var drawingManager: DrawingManager
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "pencil.tip")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            
            Slider(
                value: Binding(
                    get: { drawingManager.strokeSettings.width },
                    set: { drawingManager.strokeSettings.width = $0 }
                ),
                in: 1...20,
                step: 1
            )
            .frame(width: 80)
            
            Text("\(Int(drawingManager.strokeSettings.width))")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .frame(width: 24)
        }
    }
}

// MARK: - Undo/Redo Buttons
struct UndoRedoButtons: View {
    @EnvironmentObject var drawingManager: DrawingManager
    
    var body: some View {
        HStack(spacing: 4) {
            Button(action: { drawingManager.undo() }) {
                Image(systemName: "arrow.uturn.backward")
            }
            .buttonStyle(.plain)
            .disabled(drawingManager.elements.isEmpty)
            .help("Undo")
            
            Button(action: { drawingManager.redo() }) {
                Image(systemName: "arrow.uturn.forward")
            }
            .buttonStyle(.plain)
            .help("Redo")
        }
        .foregroundStyle(drawingManager.elements.isEmpty ? .tertiary : .primary)
    }
}

// MARK: - Passthrough Button
struct PassthroughButton: View {
    @EnvironmentObject var overlayEngine: OverlayEngine
    
    var body: some View {
        Button(action: { overlayEngine.togglePassthrough() }) {
            HStack(spacing: 4) {
                Image(systemName: overlayEngine.isPassthrough ? "hand.point.up.left" : "hand.draw")
                Text(overlayEngine.isPassthrough ? "Passthrough" : "Draw")
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(overlayEngine.isPassthrough ? Color.orange.opacity(0.2) : Color.accentColor.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Export Panel View
struct ExportPanelView: View {
    @EnvironmentObject var exportManager: ExportManager
    @Environment(\.dismiss) private var dismiss
    
    @State private var isExporting = false
    
    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                Image(systemName: "square.and.arrow.down")
                    .font(.title2)
                Text("Export Screenshot")
                    .font(.title2.bold())
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            Divider()
            
            // Format selection
            VStack(alignment: .leading, spacing: 8) {
                Text("Format")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                
                HStack(spacing: 12) {
                    ForEach(ExportFormat.allCases) { format in
                        FormatButton(format: format, isSelected: exportManager.settings.format == format) {
                            exportManager.settings.format = format
                        }
                    }
                }
            }
            
            // Scale selection
            VStack(alignment: .leading, spacing: 8) {
                Text("Resolution")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                
                HStack(spacing: 12) {
                    ForEach(ExportSettings.presets, id: \.name) { preset in
                        ScaleButton(name: preset.name, scale: preset.settings.scale, isSelected: exportManager.settings.scale == preset.settings.scale) {
                            exportManager.settings.scale = preset.settings.scale
                        }
                    }
                }
            }
            
            Spacer()
            
            // Export button
            Button(action: exportCurrent) {
                HStack {
                    if isExporting {
                        ProgressView()
                            .controlSize(.small)
                        Text("Exporting...")
                    } else {
                        Image(systemName: "square.and.arrow.down")
                        Text("Export")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
            }
            .buttonStyle(.borderedProminent)
            .disabled(isExporting)
        }
        .padding(24)
        .frame(width: 400, height: 350)
        .presentationDetents([.height(350)])
    }
    
    private func exportCurrent() {
        isExporting = true
        Task {
            _ = try await exportManager.captureAndExport()
            await MainActor.run {
                isExporting = false
                dismiss()
            }
        }
    }
}

// MARK: - Format Button
struct FormatButton: View {
    let format: ExportFormat
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: format.systemImage)
                    .font(.title2)
                Text(format.rawValue)
                    .font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(isSelected ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Scale Button
struct ScaleButton: View {
    let name: String
    let scale: CGFloat
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(name)
                    .font(.caption.weight(.medium))
                Text("\(Int(scale * 100))%")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isSelected ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }
}
