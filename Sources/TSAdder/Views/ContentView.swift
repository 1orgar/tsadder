import SwiftUI
import AppKit

public struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    public var body: some View {
        ZStack {
            if let currentItem = appState.pendingItems.first {
                AddTorrentView(
                    item: currentItem,
                    queuedCount: appState.pendingItems.count,
                    onOpenSettings: {
                        appState.showSettings = true
                    },
                    onClose: {
                        appState.removeItem(currentItem)
                    }
                )
                .id(currentItem.id)
            } else {
                SettingsView(
                    onClose: {
                        SettingsManager.shared.save()
                        NSApplication.shared.terminate(nil)
                    }
                )
            }
        }
        .sheet(isPresented: $appState.showSettings) {
            SettingsView(onClose: {
                appState.showSettings = false
            })
        }
        .alert(
            "Ошибка открытия ссылки или файла",
            isPresented: Binding(
                get: { appState.inputErrorMessage != nil },
                set: { if !$0 { appState.inputErrorMessage = nil } }
            ),
            actions: {
                Button("ОК", role: .cancel) {
                    appState.inputErrorMessage = nil
                }
            },
            message: {
                Text(appState.inputErrorMessage ?? "")
            }
        )
    }
}
