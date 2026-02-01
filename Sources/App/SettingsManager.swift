import SwiftUI
import Combine
import Carbon

// MARK: - Key Code to String Helper
private func keyCodeToString(_ keyCode: UInt16) -> String {
    switch keyCode {
    case UInt16(kVK_ANSI_A): return "A"
    case UInt16(kVK_ANSI_B): return "B"
    case UInt16(kVK_ANSI_C): return "C"
    case UInt16(kVK_ANSI_D): return "D"
    case UInt16(kVK_ANSI_E): return "E"
    case UInt16(kVK_ANSI_F): return "F"
    case UInt16(kVK_ANSI_G): return "G"
    case UInt16(kVK_ANSI_H): return "H"
    case UInt16(kVK_ANSI_I): return "I"
    case UInt16(kVK_ANSI_J): return "J"
    case UInt16(kVK_ANSI_K): return "K"
    case UInt16(kVK_ANSI_L): return "L"
    case UInt16(kVK_ANSI_M): return "M"
    case UInt16(kVK_ANSI_N): return "N"
    case UInt16(kVK_ANSI_O): return "O"
    case UInt16(kVK_ANSI_P): return "P"
    case UInt16(kVK_ANSI_Q): return "Q"
    case UInt16(kVK_ANSI_R): return "R"
    case UInt16(kVK_ANSI_S): return "S"
    case UInt16(kVK_ANSI_T): return "T"
    case UInt16(kVK_ANSI_U): return "U"
    case UInt16(kVK_ANSI_V): return "V"
    case UInt16(kVK_ANSI_W): return "W"
    case UInt16(kVK_ANSI_X): return "X"
    case UInt16(kVK_ANSI_Y): return "Y"
    case UInt16(kVK_ANSI_Z): return "Z"
    case UInt16(kVK_ANSI_0): return "0"
    case UInt16(kVK_ANSI_1): return "1"
    case UInt16(kVK_ANSI_2): return "2"
    case UInt16(kVK_ANSI_3): return "3"
    case UInt16(kVK_ANSI_4): return "4"
    case UInt16(kVK_ANSI_5): return "5"
    case UInt16(kVK_ANSI_6): return "6"
    case UInt16(kVK_ANSI_7): return "7"
    case UInt16(kVK_ANSI_8): return "8"
    case UInt16(kVK_ANSI_9): return "9"
    case UInt16(kVK_Return): return "↵"
    case UInt16(kVK_Escape): return "⎋"
    case UInt16(kVK_Delete): return "⌫"
    case UInt16(kVK_Tab): return "⇥"
    case UInt16(kVK_Space): return " "
    case UInt16(kVK_F1): return "F1"
    case UInt16(kVK_F2): return "F2"
    case UInt16(kVK_F3): return "F3"
    case UInt16(kVK_F4): return "F4"
    case UInt16(kVK_F5): return "F5"
    case UInt16(kVK_F6): return "F6"
    case UInt16(kVK_F7): return "F7"
    case UInt16(kVK_F8): return "F8"
    case UInt16(kVK_F9): return "F9"
    case UInt16(kVK_F10): return "F10"
    case UInt16(kVK_F11): return "F11"
    case UInt16(kVK_F12): return "F12"
    default: return "?"
    }
}

// MARK: - Settings Manager
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()
    
    @Published var hotkeys: HotkeySettings
    @Published var appearance: AppearanceSettings
    @Published var drawing: DrawingSettings
    @Published var export: AppExportSettings
    
    private let userDefaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var cancellables = Set<AnyCancellable>()
    
    private init() {
        self.userDefaults = UserDefaults(suiteName: "group.com.clearboard") ?? .standard
        
        // Load saved settings or use defaults
        self.hotkeys = Self.loadSettings(key: "hotkeys", default: HotkeySettings.default)
        self.appearance = Self.loadSettings(key: "appearance", default: AppearanceSettings.default)
        self.drawing = Self.loadSettings(key: "drawing", default: DrawingSettings.default)
        self.export = Self.loadSettings(key: "export", default: AppExportSettings.default)
        
        // Auto-save on changes
        setupAutoSave()
    }
    
    // MARK: - Auto Save
    private func setupAutoSave() {
        $hotkeys
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] settings in
                self?.saveSettings(settings, key: "hotkeys")
            }
            .store(in: &cancellables)
        
        $appearance
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] settings in
                self?.saveSettings(settings, key: "appearance")
            }
            .store(in: &cancellables)
        
        $drawing
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] settings in
                self?.saveSettings(settings, key: "drawing")
            }
            .store(in: &cancellables)
        
        $export
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] settings in
                self?.saveSettings(settings, key: "export")
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Persistence
    private func saveSettings<T: Codable>(_ settings: T, key: String) {
        guard let data = try? encoder.encode(settings) else { return }
        userDefaults.set(data, forKey: key)
    }
    
    private static func loadSettings<T: Codable>(key: String, default defaultValue: T) -> T {
        guard let data = UserDefaults(suiteName: "group.com.clearboard")?.data(forKey: key),
              let settings = try? JSONDecoder().decode(T.self, from: data) else {
            return defaultValue
        }
        return settings
    }
    
    func resetToDefaults() {
        hotkeys = .default
        appearance = .default
        drawing = .default
        export = .default
    }
}

// MARK: - Hotkey Settings
struct HotkeySettings: Codable, Equatable {
    var toggleOverlay: UInt16
    var clearCanvas: UInt16
    var undo: UInt16
    var redo: UInt16
    var passthrough: UInt16
    var export: UInt16
    
    static let `default` = HotkeySettings(
        toggleOverlay: UInt16(kVK_ANSI_O),
        clearCanvas: UInt16(kVK_ANSI_C),
        undo: UInt16(kVK_ANSI_Z),
        redo: UInt16(kVK_ANSI_Z),
        passthrough: UInt16(kVK_ANSI_P),
        export: UInt16(kVK_ANSI_E)
    )
}

// MARK: - Appearance Settings
struct AppearanceSettings: Codable, Equatable {
    var toolbarPosition: ToolbarPosition
    var showToolbarLabels: Bool
    var autoHideToolbar: Bool
    var toolbarOpacity: Double
    
    enum ToolbarPosition: String, Codable, CaseIterable {
        case top
        case bottom
        case floating
        
        var displayName: String {
            switch self {
            case .top: return "Top"
            case .bottom: return "Bottom"
            case .floating: return "Floating"
            }
        }
    }
    
    static let `default` = AppearanceSettings(
        toolbarPosition: .top,
        showToolbarLabels: true,
        autoHideToolbar: false,
        toolbarOpacity: 0.85
    )
}

// MARK: - Drawing Settings
struct DrawingSettings: Codable, Equatable {
    var defaultTool: ToolType
    var strokeSmoothing: Double
    var showPressureIndicator: Bool
    var rememberLastColor: Bool
    var rememberLastStroke: Bool
    
    static let `default` = DrawingSettings(
        defaultTool: .pen,
        strokeSmoothing: 0.5,
        showPressureIndicator: true,
        rememberLastColor: true,
        rememberLastStroke: true
    )
}

// MARK: - Export Settings
struct AppExportSettings: Codable, Equatable {
    var defaultFormat: ExportFormat
    var autoSaveEnabled: Bool
    var autoSavePath: String
    var scale: Double
    
    enum ExportFormat: String, Codable, CaseIterable, Identifiable {
        case png = "PNG"
        case pdf = "PDF"
        case svg = "SVG"
        
        var id: String { rawValue }
        var displayName: String { rawValue }
    }
    
    static let `default` = AppExportSettings(
        defaultFormat: .png,
        autoSaveEnabled: false,
        autoSavePath: "",
        scale: 2.0
    )
}

// MARK: - Settings View (macOS)
#if os(macOS)
struct SettingsView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @EnvironmentObject var settingsManager: SettingsManager
    
    @State private var selectedTab: SettingsTab = .general
    
    var body: some View {
        VStack(spacing: 0) {
            // Sidebar
            HStack(spacing: 0) {
                VStack(spacing: 4) {
                    ForEach(SettingsTab.allCases) { tab in
                        SettingsTabButton(tab: tab, isSelected: selectedTab == tab) {
                            selectedTab = tab
                        }
                    }
                }
                .padding(.vertical, 8)
                .frame(width: 180)
                .background(Color(white: 0.1))
                
                Divider()
                
                // Content
                VStack {
                    switch selectedTab {
                    case .general:
                        GeneralSettingsView()
                    case .hotkeys:
                        HotkeysSettingsView()
                    case .appearance:
                        AppearanceSettingsView()
                    case .drawing:
                        DrawingSettingsView()
                    case .export:
                        ExportSettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 700, height: 500)
    }
}

// MARK: - Settings Tab
enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case hotkeys = "Shortcuts"
    case appearance = "Appearance"
    case drawing = "Drawing"
    case export = "Export"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .general: return "gear"
        case .hotkeys: return "keyboard"
        case .appearance: return "paintbrush"
        case .drawing: return "pencil"
        case .export: return "square.and.arrow.down"
        }
    }
}

// MARK: - Settings Tab Button
struct SettingsTabButton: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: tab.icon)
                    .frame(width: 20)
                Text(tab.rawValue)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .primary : .secondary)
    }
}

// MARK: - General Settings View
struct GeneralSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("General")
                    .font(.title2.bold())
                    .padding(.bottom)
                
                // Launch at login
                Toggle("Launch at login", isOn: .constant(false))
                
                // Check for updates
                Toggle("Automatically check for updates", isOn: .constant(true))
                
                Divider()
                
                // Reset button
                Button("Reset all settings to defaults") {
                    settingsManager.resetToDefaults()
                }
                .foregroundStyle(.red)
                
                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - Hotkeys Settings View
struct HotkeysSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Keyboard Shortcuts")
                    .font(.title2.bold())
                    .padding(.bottom)
                
                // Hotkey rows
                HotkeyRow(label: "Toggle Overlay", keyCode: $settingsManager.hotkeys.toggleOverlay, defaultKeyCode: HotkeySettings.default.toggleOverlay)
                HotkeyRow(label: "Clear Canvas", keyCode: $settingsManager.hotkeys.clearCanvas, defaultKeyCode: HotkeySettings.default.clearCanvas)
                HotkeyRow(label: "Undo", keyCode: $settingsManager.hotkeys.undo, defaultKeyCode: HotkeySettings.default.undo)
                HotkeyRow(label: "Redo", keyCode: $settingsManager.hotkeys.redo, defaultKeyCode: HotkeySettings.default.redo)
                HotkeyRow(label: "Toggle Passthrough", keyCode: $settingsManager.hotkeys.passthrough, defaultKeyCode: HotkeySettings.default.passthrough)
                HotkeyRow(label: "Export", keyCode: $settingsManager.hotkeys.export, defaultKeyCode: HotkeySettings.default.export)
                
                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - Hotkey Row
struct HotkeyRow: View {
    let label: String
    @Binding var keyCode: UInt16
    let defaultKeyCode: UInt16
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            HStack(spacing: 4) {
                // Modifier badges
                Text("⌘⇧")
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                
                Text(keyCodeToString(keyCode) ?? "?")
                    .font(.system(size: 14, design: .monospaced))
                    .frame(width: 32)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            
            Button("Reset") {
                keyCode = defaultKeyCode
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Appearance Settings View
struct AppearanceSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Appearance")
                    .font(.title2.bold())
                    .padding(.bottom)
                
                // Toolbar position
                VStack(alignment: .leading, spacing: 8) {
                    Text("Toolbar Position")
                        .font(.subheadline.weight(.medium))
                    
                    Picker("Position", selection: $settingsManager.appearance.toolbarPosition) {
                        ForEach(AppearanceSettings.ToolbarPosition.allCases, id: \.self) { position in
                            Text(position.displayName).tag(position)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                // Show labels
                Toggle("Show toolbar labels", isOn: $settingsManager.appearance.showToolbarLabels)
                
                // Auto-hide
                Toggle("Auto-hide toolbar when not drawing", isOn: $settingsManager.appearance.autoHideToolbar)
                
                // Opacity slider
                VStack(alignment: .leading, spacing: 8) {
                    Text("Toolbar Opacity: \(Int(settingsManager.appearance.toolbarOpacity * 100))%")
                        .font(.subheadline.weight(.medium))
                    
                    Slider(value: $settingsManager.appearance.toolbarOpacity, in: 0.5...1.0)
                }
                
                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - Drawing Settings View
struct DrawingSettingsView: View {
    @EnvironmentObject var drawingManager: DrawingManager
    @EnvironmentObject var settingsManager: SettingsManager
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Drawing")
                    .font(.title2.bold())
                    .padding(.bottom)
                
                // Default tool
                VStack(alignment: .leading, spacing: 8) {
                    Text("Default Tool")
                        .font(.subheadline.weight(.medium))
                    
                    Picker("Tool", selection: $settingsManager.drawing.defaultTool) {
                        ForEach(ToolType.allCases) { tool in
                            Label(tool.displayName, systemImage: tool.icon).tag(tool)
                        }
                    }
                    .pickerStyle(.menu)
                }
                
                // Stroke smoothing
                VStack(alignment: .leading, spacing: 8) {
                    Text("Stroke Smoothing: \(Int(settingsManager.drawing.strokeSmoothing * 100))%")
                        .font(.subheadline.weight(.medium))
                    
                    Slider(value: $settingsManager.drawing.strokeSmoothing, in: 0...1.0)
                }
                
                Divider()
                
                // Memory settings
                Toggle("Remember last used color", isOn: $settingsManager.drawing.rememberLastColor)
                Toggle("Remember last used stroke width", isOn: $settingsManager.drawing.rememberLastStroke)
                
                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - Export Settings View
struct ExportSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Export")
                    .font(.title2.bold())
                    .padding(.bottom)
                
                // Default format
                VStack(alignment: .leading, spacing: 8) {
                    Text("Default Format")
                        .font(.subheadline.weight(.medium))
                    
                    Picker("Format", selection: $settingsManager.export.defaultFormat) {
                        ForEach(AppExportSettings.ExportFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                // Default scale
                VStack(alignment: .leading, spacing: 8) {
                    Text("Default Scale")
                        .font(.subheadline.weight(.medium))
                    
                    Picker("Scale", selection: $settingsManager.export.scale) {
                        Text("1x").tag(CGFloat(1.0))
                        Text("2x (Retina)").tag(CGFloat(2.0))
                        Text("4x (Print)").tag(CGFloat(4.0))
                    }
                    .pickerStyle(.segmented)
                }
                
                // Include background
                Toggle("Include screen background by default", isOn: .constant(true))
                
                Spacer()
            }
            .padding(24)
        }
    }
}

#endif
