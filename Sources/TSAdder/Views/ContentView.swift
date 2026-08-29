import SwiftUI
import AppKit

public struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showingSettingsModal: Bool = false

    public var body: some View {
        ZStack {
            if !appState.pendingMagnets.isEmpty {
                // If there are magnet links to add
                if let currentMagnet = appState.pendingMagnets.first {
                    AddTorrentView(
                        magnetLink: currentMagnet,
                        onOpenSettings: {
                            showingSettingsModal = true
                        },
                        onClose: {
                            appState.removeMagnet(currentMagnet)
                        }
                    )
                }
            } else {
                // Default view when app is opened directly: Settings
                SettingsView(
                    onClose: {
                        NSApplication.shared.terminate(nil)
                    }
                )
            }
        }
        .sheet(isPresented: $showingSettingsModal) {
            SettingsView(onClose: {
                showingSettingsModal = false
            })
        }
    }
}
