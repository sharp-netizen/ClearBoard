import SwiftUI

// MARK: - Header Button with Press Feedback
struct HeaderButton: View {
    let icon: String
    let action: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
        }
        .buttonStyle(.plain)
        .scaleEffect(isPressed ? 0.8 : 1.0)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

// MARK: - ClearBoard Toolbar Model
struct ColorSwatch: Identifiable {
    let id = UUID()
    let color: Color
    let name: String
}

// MARK: - ClearBoard Toolbar View
struct ClearBoardToolbarView: View {
    @Binding var selectedTool: ToolType
    @Binding var selectedColor: Color
    @Binding var isPassthrough: Bool
    @Binding var isExpanded: Bool
    
    @State private var hoveredTool: ToolType?
    @State private var showColorPicker: Bool = false
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging: Bool = false
    
    private let colors: [ColorSwatch] = [
        ColorSwatch(color: .red, name: "Red"),
        ColorSwatch(color: .orange, name: "Orange"),
        ColorSwatch(color: .yellow, name: "Yellow"),
        ColorSwatch(color: .green, name: "Green"),
        ColorSwatch(color: .blue, name: "Blue"),
        ColorSwatch(color: .purple, name: "Purple"),
        ColorSwatch(color: .pink, name: "Pink"),
        ColorSwatch(color: .white, name: "White"),
    ]
    private let tools: [ToolType] = [.pen, .marker, .eraser, .rectangle, .circle]
    
    var body: some View {
        toolbarContent
            .frame(width: isExpanded ? 280 : 48, height: isExpanded ? nil : 48)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isExpanded)
    }
    
    // MARK: - Toolbar Content
    @ViewBuilder
    private var toolbarContent: some View {
        VStack(spacing: 0) {
            // Draggable header
            headerView
            
            if isExpanded {
                Divider()
                    .opacity(0.4)
                
                // Main toolbar content
                VStack(spacing: 12) {
                    // Drawing Tools Row
                    toolRow
                    
                    Divider()
                        .padding(.horizontal, 10)
                        .opacity(0.4)
                    
                    // Color Palette (Vertical Display)
                    colorSection
                    
                    Divider()
                        .padding(.horizontal, 10)
                        .opacity(0.4)
                    
                    // Utility Row
                    utilityRow
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 10)
            }
        }
        .background(
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 15, x: 0, y: 8)
        )
        .offset(y: dragOffset.height)
        .gesture(
            DragGesture()
                .onChanged { value in
                    dragOffset = CGSize(width: 0, height: value.translation.height)
                    isDragging = true
                }
                .onEnded { value in
                    // Notify parent window to move
                    NotificationCenter.default.post(
                        name: .moveToolbarWindow,
                        object: nil,
                        userInfo: ["delta": value.translation]
                    )
                    dragOffset = .zero
                    isDragging = false
                }
        )
    }
    
    // MARK: - Header
    private var headerView: some View {
        HStack(spacing: 8) {
            // Draggable grip indicator
            HStack(spacing: 3) {
                Circle().fill(Color.secondary.opacity(0.6)).frame(width: 4, height: 4)
                Circle().fill(Color.secondary.opacity(0.6)).frame(width: 4, height: 4)
                Circle().fill(Color.secondary.opacity(0.6)).frame(width: 4, height: 4)
            }
            .opacity(isExpanded ? 1 : 0)
            
            Text("ClearBoard")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.secondary.opacity(0.8))
                .opacity(isExpanded ? 1 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            // Hide toolbar button
            HeaderButton(icon: "xmark", action: {
                NotificationCenter.default.post(name: .hideToolbar, object: nil)
            })
            
            // Collapse/Expand button
            HeaderButton(icon: isExpanded ? "chevron.down" : "chevron.up") {
                withAnimation { isExpanded.toggle() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.03))
    }
    
    // MARK: - Tool Row
    private var toolRow: some View {
        HStack(spacing: 6) {
            ForEach(tools, id: \.self) { tool in
                ToolButtonView(
                    tool: tool,
                    isSelected: selectedTool == tool,
                    isHovered: hoveredTool == tool
                )
                .onTapGesture {
                    withAnimation { selectedTool = tool }
                }
                .onHover { hovering in
                    hoveredTool = hovering ? tool : nil
                }
            }
            
            // Arrow tool
            ArrowToolButton(selectedTool: selectedTool) {
                withAnimation { selectedTool = .arrow }
            }
            
            Spacer()
        }
        .padding(.horizontal, 4)
    }
    
    // MARK: - Color Section (Vertical Grid + Color Picker)
    private var colorSection: some View {
        VStack(spacing: 8) {
            // Color label
            HStack {
                Text("Colors")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary.opacity(0.6))
                Spacer()
                
                // Color picker button
                Button(action: { showColorPicker.toggle() }) {
                    Image(systemName: showColorPicker ? "paintpalette.fill" : "paintpalette")
                        .font(.system(size: 10))
                        .foregroundColor(showColorPicker ? .accentColor : .secondary)
                }
                .buttonStyle(.plain)
            }
            
            // Built-in Color Picker
            if showColorPicker {
                ColorPicker("Choose Color", selection: $selectedColor)
                    .labelsHidden()
                    .frame(height: 100)
                    .padding(.horizontal, 4)
            }
            
            // Vertical color grid (2 columns of 4)
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ], spacing: 8) {
                ForEach(colors) { swatch in
                    ColorButton(
                        color: swatch.color,
                        name: swatch.name,
                        isSelected: selectedColor == swatch.color
                    )
                    .onTapGesture {
                        withAnimation { 
                            selectedColor = swatch.color
                            showColorPicker = false
                        }
                    }
                }
            }
            
            // Current color indicator
            HStack(spacing: 6) {
                Circle()
                    .fill(selectedColor)
                    .frame(width: 16, height: 16)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.3), lineWidth: 1)
                    )
                
                Text("Custom")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                
                Spacer()
            }
            .padding(.top, 4)
            
            // Passthrough Toggle
            PassthroughToggle(isOn: $isPassthrough)
                .padding(.top, 6)
        }
    }
    
    // MARK: - Utility Row
    private var utilityRow: some View {
        HStack(spacing: 6) {
            // Resize/Expand
            Button(action: {}) {
                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            
            Spacer()
            
            // Clear All
            Button(action: {}) {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundColor(.red.opacity(0.7))
                    .frame(width: 32, height: 32)
                    .background(Color.red.opacity(0.1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Color Button (Individual Color)
struct ColorButton: View {
    let color: Color
    let name: String
    let isSelected: Bool
    
    @State private var isPressed = false
    
    var body: some View {
        HStack(spacing: 8) {
            // Large color swatch
            Circle()
                .fill(color)
                .frame(width: isPressed ? 18 : (isSelected ? 22 : 18), height: isPressed ? 18 : (isSelected ? 22 : 18))
                .overlay(
                    Circle()
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color.white.opacity(0.3),
                            lineWidth: isSelected ? 2 : 1
                        )
                )
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: isSelected)
            
            // Color name
            Text(name)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(.primary.opacity(0.8))
                .opacity(isSelected ? 1 : 0.5)
            
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.white.opacity(0.05))
        )
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

// MARK: - Arrow Tool Button
struct ArrowToolButton: View {
    let selectedTool: ToolType
    let action: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.right")
                .font(.system(size: 14, weight: selectedTool == .arrow ? .bold : .regular))
                .foregroundColor(selectedTool == .arrow ? .white : .secondary)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(selectedTool == .arrow ? Color.accentColor : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(isPressed ? 0.85 : (selectedTool == .arrow ? 1.1 : 1.0))
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

// MARK: - Tool Button View
struct ToolButtonView: View {
    let tool: ToolType
    let isSelected: Bool
    let isHovered: Bool
    
    @State private var isPressed = false
    
    var body: some View {
        Image(systemName: tool.icon)
            .font(.system(size: 14, weight: isSelected ? .bold : .regular))
            .foregroundColor(foregroundColor)
            .frame(width: 32, height: 32)
            .background(backgroundShape)
            .clipShape(Circle())
            .scaleEffect(isPressed ? 0.85 : (isSelected ? 1.1 : 1.0))
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isSelected)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in isPressed = true }
                    .onEnded { _ in isPressed = false }
            )
    }
    
    private var foregroundColor: Color {
        isSelected ? .white : (isHovered ? .primary : .secondary)
    }
    
    private var backgroundShape: Color {
        if isSelected {
            return Color.accentColor
        } else if isHovered {
            return Color.white.opacity(0.2)
        } else {
            return Color.clear
        }
    }
}

// MARK: - Passthrough Toggle
struct PassthroughToggle: View {
    @Binding var isOn: Bool
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: { withAnimation { isOn.toggle() } }) {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "hand.tap.fill" : "hand.tap")
                    .font(.system(size: 11))
                Text("Passthrough")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
            }
            .foregroundColor(isOn ? .white : .secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(isOn ? Color.accentColor : Color.white.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let moveToolbarWindow = Notification.Name("moveToolbarWindow")
    static let hideToolbar = Notification.Name("hideToolbar")
}

// MARK: - Visual Effect View
struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: NSViewRepresentableContext<VisualEffectView>) -> NSVisualEffectView {
        let visualEffectView = NSVisualEffectView()
        visualEffectView.material = material
        visualEffectView.blendingMode = blendingMode
        visualEffectView.state = .active
        return visualEffectView
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: NSViewRepresentableContext<VisualEffectView>) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

// MARK: - Preview
#if DEBUG
struct ClearBoardToolbarView_Previews: PreviewProvider {
    static var previews: some View {
        ClearBoardToolbarView(
            selectedTool: .constant(.pen),
            selectedColor: .constant(.red),
            isPassthrough: .constant(false),
            isExpanded: .constant(true)
        )
        .frame(width: 280, height: 400)
        .preferredColorScheme(.dark)
    }
}
#endif
