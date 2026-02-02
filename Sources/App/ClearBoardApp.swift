import SwiftUI

@main
struct ClearBoardApp: App {
    @StateObject private var overlayEngine = OverlayEngine.shared
    @StateObject private var drawingManager = DrawingManager.shared
    
    @Environment(\.scenePhase) private var scenePhase
    
    init() {
        #if os(macOS)
        // Force initialization of OverlayEngine to create status bar icon immediately
        _ = OverlayEngine.shared
        #endif
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(overlayEngine)
                .environmentObject(drawingManager)
                .environmentObject(SettingsManager.shared)
                .onAppear {
                    #if os(macOS)
                    // Set app to accessory mode so menu bar icon stays visible
                    NSApp.setActivationPolicy(.accessory)
                    // Close welcome window if open
                    if overlayEngine.isActive {
                        overlayEngine.deactivate()
                    }
                    #endif
                }
        }
        .onChange(of: scenePhase) { _, newPhase in
            handleScenePhaseChange(newPhase)
        }
        #if os(macOS)
        Settings {
            SettingsView()
                .environmentObject(drawingManager)
                .environmentObject(SettingsManager.shared)
        }
        #endif
    }
    
    private func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            break
        case .inactive:
            break
        case .background:
            break
        @unknown default:
            break
        }
    }
}

// MARK: - Content View (Platform-Agnostic Root)
struct ContentView: View {
    #if os(macOS)
    var body: some View {
        WelcomeView()
            .frame(width: 400, height: 300)
    }
    #else
    var body: some View {
        WelcomeView()
    }
    #endif
}

// MARK: - Welcome View
struct WelcomeView: View {
    @EnvironmentObject var overlayEngine: OverlayEngine
    
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 64))
                .foregroundStyle(.blue)
            
            Text("ClearBoard")
                .font(.largeTitle.bold())
            
            Text("Annotate over any app, instantly.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            #if os(macOS)
            Button(action: { overlayEngine.toggle() }) {
                Label("Show Overlay", systemImage: "display")
                    .frame(minWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("O", modifiers: [.command, .shift])
            
            Text("Press ⌘⇧O to toggle overlay")
                .font(.caption)
                .foregroundStyle(.tertiary)
            #else
            Button(action: { overlayEngine.activate() }) {
                Label("Open Overlay", systemImage: "plus.app")
                    .frame(minWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            #endif
        }
        .padding()
    }
}

#Preview {
    ContentView()
        .environmentObject(OverlayEngine.shared)
        .environmentObject(DrawingManager.shared)
        .environmentObject(SettingsManager.shared)
}
