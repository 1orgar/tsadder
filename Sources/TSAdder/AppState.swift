import Foundation
import SwiftUI
import AppKit

@MainActor
public final class AppState: ObservableObject {
    public static let shared = AppState()

    @Published public var pendingMagnets: [MagnetLink] = []
    @Published public var showSettings: Bool = false
    public var didOpenWithURL: Bool = false

    private init() {}

    public func handleURL(_ url: URL) {
        if let magnet = MagnetLink(url: url) {
            didOpenWithURL = true
            if !pendingMagnets.contains(where: { $0.infoHash == magnet.infoHash }) {
                pendingMagnets.append(magnet)
            }
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    public func handleMagnetString(_ magnetString: String) {
        if let magnet = MagnetLink(urlString: magnetString) {
            didOpenWithURL = true
            if !pendingMagnets.contains(where: { $0.infoHash == magnet.infoHash }) {
                pendingMagnets.append(magnet)
            }
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    public func removeMagnet(_ magnet: MagnetLink) {
        pendingMagnets.removeAll { $0.id == magnet.id }
        if pendingMagnets.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if self.pendingMagnets.isEmpty {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
    }
}
