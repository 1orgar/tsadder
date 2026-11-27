import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        SettingsManager.shared.save()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Handle command line arguments (magnet:... or path/to/file.torrent)
        let args = CommandLine.arguments.dropFirst()
        for arg in args {
            if arg.lowercased().hasPrefix("magnet:") {
                Task { @MainActor in
                    AppState.shared.handleMagnetString(arg)
                }
            } else if arg.lowercased().hasSuffix(".torrent") {
                let fileURL = URL(fileURLWithPath: arg)
                Task { @MainActor in
                    AppState.shared.handleTorrentFileURL(fileURL)
                }
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            Task { @MainActor in
                AppState.shared.handleURL(url)
            }
        }
    }
}

@main
struct TSAdderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState.shared

    var body: some Scene {
        Window("TSAdder", id: "main") {
            ContentView()
                .environmentObject(appState)
                .onOpenURL { url in
                    appState.handleURL(url)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Открыть .torrent файл...") {
                    appState.openTorrentFilePanel()
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            CommandGroup(after: .appInfo) {
                Button("Настройки...") {
                    if !appState.pendingItems.isEmpty {
                        appState.showSettings = true
                    } else {
                        NSApplication.shared.activate(ignoringOtherApps: true)
                    }
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
