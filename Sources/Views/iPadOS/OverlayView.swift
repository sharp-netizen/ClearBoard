import SwiftUI
import PencilKit

// MARK: - Overlay View (iPadOS)
struct OverlayView: View {
    @EnvironmentObject var overlayEngine: OverlayEngine
    @EnvironmentObject var drawingManager: DrawingManager
    @StateObject private var exportManager = ExportManager.shared
    
    @State private var showingPalette = false
    @State private var showingExport = false
    @State private var showingClearConfirmation = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Drawing canvas
                iPadOSDrawingCanvas()
                    .ignoresSafeArea()
                
                // Passthrough indicator
                if overlayEngine.isPassthrough {
                    PassthroughIndicator()
                }
                
                // Floating Action Button
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        FloatingActionButtonView(
                            isExpanded: $showingPalette,
                            onToggle: { showingPalette.toggle() }
                        )
                        .padding(.trailing, 24)
                        .padding(.bottom, 100)
                    }
                }
                
                // Expanded palette
                if showingPalette {
                    ExpandedPaletteView(
                        isExpanded: $showingPalette,
                        showingExport: $showingExport,
                        showingClearConfirmation: $showingClearConfirmation
                    )
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .onTapGesture {
                if showingPalette {
                    withAnimation(.spring(response: 0.3)) {
                        showingPalette = false
                    }
                }
            }
        }
        .background(.clear)
        .ignoresSafeArea()
        .alert("Clear All?", isPresented: $showingClearConfirmation) {
            Button("Clear", role: .destructive) {
                drawingManager.clear()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will remove all annotations.")
        }
        .sheet(isPresented: $showingExport) {
            iOSExportSheet()
        }
    }
}

// MARK: - iPadOS Drawing Canvas
struct iPadOSDrawingCanvas: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @StateObject private var canvasViewModel = PencilKitCanvasViewModel()
    
    var body: some View {
        ZStack {
            // PencilKit canvas
            PencilKitCanvasView(viewModel: canvasViewModel)
                .opacity(drawingManager.currentTool == .laserPointer ? 0 : 1)
            
            // Laser pointer overlay
            if drawingManager.currentTool == .laserPointer {
                LaserPointerView(manager: canvasViewModel.laserPointer)
                    .allowsHitTesting(false)
            }
        }
        .gesture(drawingGesture)
        .onAppear {
            canvasViewModel.setupCanvas()
        }
    }
    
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
        if drawingManager.currentTool == .laserPointer {
            canvasViewModel.laserPointer.show(at: value.location)
            return
        }
        
        if !drawingManager.isDrawing {
            drawingManager.beginStroke(at: value.location)
        }
        drawingManager.continueStroke(to: value.location)
    }
    
    private func handleDragEnd(_ value: DragGesture.Value) {
        if drawingManager.currentTool == .laserPointer {
            canvasViewModel.laserPointer.show(at: value.location)
        } else {
            drawingManager.endStroke()
        }
    }
}

// MARK: - PencilKit Canvas ViewModel
final class PencilKitCanvasViewModel: ObservableObject {
    @Published var canvasView: PKCanvasView?
    @Published var selectedTool: PKInkingTool?
    @Published var currentColor: UIColor = .systemBlue
    @Published var currentWidth: CGFloat = 3
    
    @PublishedObject var laserPointer = LaserPointerManager()
    
    func setupCanvas() {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.tool = currentTool
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        
        // Enable Apple Pencil support
        canvas.allowsFingerDrawing = true
        canvas.showsHorizontalScrollIndicator = false
        canvas.showsVerticalScrollIndicator = false
        
        canvasView = canvas
    }
    
    var currentTool: PKInkingTool {
        PKInkingTool(.pen, color: currentColor, width: currentWidth)
    }
    
    func updateTool(_ tool: ToolType) {
        switch tool {
        case .pen:
            selectedTool = PKInkingTool(.pen, color: currentColor, width: currentWidth)
        case .highlighter:
            selectedTool = PKInkingTool(.marker, color: currentColor.withAlphaComponent(0.4), width: currentWidth * 2)
        case .marker:
            selectedTool = PKInkingTool(.marker, color: currentColor, width: currentWidth)
        case .eraser:
            selectedTool = PKEraserTool(.vector)
        default:
            selectedTool = PKInkingTool(.pen, color: currentColor, width: currentWidth)
        }
        
        canvasView?.tool = selectedTool
    }
    
    func clearCanvas() {
        canvasView?.drawing = PKDrawing()
    }
}

// MARK: - PencilKit Canvas UIViewRepresentable
struct PencilKitCanvasView: UIViewRepresentable {
    @ObservedObject var viewModel: PencilKitCanvasViewModel
    
    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.delegate = context.coordinator
        canvas.drawingPolicy = .anyInput
        canvas.tool = viewModel.currentTool
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        
        // Set up tool picker
        let toolPicker = PKToolPicker()
        toolPicker.setVisible(true, forFirstResponder: canvas)
        toolPicker.addObserver(canvas)
        canvas.becomeFirstResponder()
        
        return canvas
    }
    
    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        uiView.tool = viewModel.currentTool
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel)
    }
    
    class Coordinator: NSObject, PKCanvasViewDelegate {
        let viewModel: PencilKitCanvasViewModel
        
        init(_ viewModel: PencilKitCanvasViewModel) {
            self.viewModel = viewModel
        }
    }
}

// MARK: - Floating Action Button
struct FloatingActionButtonView: View {
    @Binding var isExpanded: Bool
    let onToggle: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        ZStack {
            // Background blur
            if isExpanded {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { onToggle() }
            }
            
            // Main button
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor)
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    
                    Image(systemName: isExpanded ? "xmark" : "plus")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .scaleEffect(isPressed ? 0.9 : 1.0)
                }
                .frame(width: 64, height: 64)
            }
            .buttonStyle(.plain)
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
        }
    }
}

// MARK: - Expanded Palette
struct ExpandedPaletteView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @Binding var isExpanded: Bool
    @Binding var showingExport: Bool
    @Binding var showingClearConfirmation: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Tools row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(ToolType.allCases) { tool in
                        ToolButton(tool: tool, isSelected: drawingManager.currentTool == tool) {
                            withAnimation(.spring(response: 0.2)) {
                                drawingManager.currentTool = tool
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            
            Divider()
            
            // Color and stroke row
            HStack(spacing: 24) {
                // Color palette
                ColorPaletteView()
                
                // Stroke width
                StrokeWidthPicker()
                
                Spacer()
                
                // Action buttons
                HStack(spacing: 16) {
                    ActionButton(icon: "arrow.uturn.backward", action: { drawingManager.undo() })
                    ActionButton(icon: "trash", color: .red, action: { showingClearConfirmation = true })
                    ActionButton(icon: "square.and.arrow.down", action: { showingExport = true })
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            
            // Passthrough toggle
            PassthroughToggleView()
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, 16)
        .frame(width: 400, alignment: .bottom)
        .position(x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height - 200)
    }
}

// MARK: - Tool Button
struct ToolButton: View {
    let tool: ToolType
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: tool.icon)
                    .font(.system(size: 22))
                Text(tool.displayName)
                    .font(.caption2)
            }
            .frame(width: 60, height: 60)
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Color Palette View
struct ColorPaletteView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    
    private let colors: [Color] = [
        .red, .orange, .yellow, .green, .blue, .purple, .pink, .black, .white
    ]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Color")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            HStack(spacing: 8) {
                ForEach(colors, id: \.self) { color in
                    Circle()
                        .fill(color)
                        .frame(width: 32, height: 32)
                        .overlay(
                            Circle()
                                .stroke(Color.primary.opacity(0.2), lineWidth: 1)
                        )
                        .onTapGesture {
                            drawingManager.strokeSettings.color = CGColor(color)
                        }
                }
            }
        }
    }
}

// MARK: - Stroke Width Picker
struct StrokeWidthPicker: View {
    @EnvironmentObject var drawingManager: DrawingManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Size")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            HStack(spacing: 8) {
                ForEach([2, 5, 10, 15, 20], id: \.self) { size in
                    Circle()
                        .fill(Color.primary)
                        .frame(width: CGFloat(size), height: CGFloat(size))
                        .overlay(
                            Circle()
                                .stroke(Color.accentColor, lineWidth: drawingManager.strokeSettings.width == CGFloat(size) ? 3 : 0)
                        )
                        .onTapGesture {
                            drawingManager.strokeSettings.width = CGFloat(size)
                        }
                }
            }
        }
    }
}

// MARK: - Action Button
struct ActionButton: View {
    let icon: String
    var color: Color = .primary
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(Color.secondary.opacity(0.1))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Passthrough Toggle
struct PassthroughToggleView: View {
    @EnvironmentObject var overlayEngine: OverlayEngine
    
    var body: some View {
        Button(action: { overlayEngine.togglePassthrough() }) {
            HStack {
                Image(systemName: overlayEngine.isPassthrough ? "hand.point.up.left.fill" : "hand.draw.fill")
                Text(overlayEngine.isPassthrough ? "Passthrough Mode" : "Drawing Mode")
                    .font(.subheadline.weight(.medium))
                
                Spacer()
                
                Text(overlayEngine.isPassthrough ? "ON" : "OFF")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(overlayEngine.isPassthrough ? .green : .secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(overlayEngine.isPassthrough ? Color.green.opacity(0.15) : Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Passthrough Indicator
struct PassthroughIndicator: View {
    var body: some View {
        VStack {
            HStack {
                Image(systemName: "hand.point.up.left.fill")
                    .font(.title)
                Text("Passthrough Active")
                    .font(.headline)
            }
            .padding()
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.top, 60)
            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Export Sheet (iOS)
struct iOSExportSheet: View {
    @EnvironmentObject var exportManager: ExportManager
    @Environment(\.dismiss) private var dismiss
    
    @State private var isExporting = false
    
    var body: some View {
        NavigationStack {
            List {
                Section("Format") {
                    ForEach(ExportFormat.allCases) { format in
                        Button(action: { exportManager.settings.format = format }) {
                            HStack {
                                Image(systemName: format.systemImage)
                                Text(format.rawValue)
                                Spacer()
                                if exportManager.settings.format == format {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.accent)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
                
                Section("Resolution") {
                    ForEach(ExportSettings.presets, id: \.name) { preset in
                        Button(action: { exportManager.settings.scale = preset.settings.scale }) {
                            HStack {
                                Text(preset.name)
                                Spacer()
                                Text("\(Int(preset.settings.scale * 100))%")
                                    .foregroundStyle(.secondary)
                                if exportManager.settings.scale == preset.settings.scale {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.accent)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Export") { exportCurrent() }
                        .disabled(isExporting)
                }
            }
        }
        .presentationDetents([.medium])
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
