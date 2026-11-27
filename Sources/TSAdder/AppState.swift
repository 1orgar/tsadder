import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
public final class AppState: ObservableObject {
    public static let shared = AppState()

    @Published public var pendingItems: [TorrentInput] = []
    @Published public var showSettings: Bool = false
    @Published public var inputErrorMessage: String?
    public var didOpenWithItem: Bool = false

    private init() {}

    public func handleURL(_ url: URL) {
        if url.isFileURL {
            handleTorrentFileURL(url)
            return
        }

        if url.scheme?.lowercased() == "magnet" {
            if let magnet = MagnetLink(url: url) {
                enqueue(.magnet(magnet))
            } else {
                inputErrorMessage = "Некорректная magnet-ссылка: отсутствует валидный BTIH/BTMH хэш (xt)."
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
    }

    public func handleMagnetString(_ magnetString: String) {
        if let magnet = MagnetLink(urlString: magnetString) {
            enqueue(.magnet(magnet))
        } else {
            inputErrorMessage = "Некорректная magnet-ссылка: отсутствует валидный BTIH/BTMH хэш (xt)."
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    public func handleTorrentFileURL(_ fileURL: URL) {
        guard fileURL.pathExtension.lowercased() == "torrent" else { return }
        if let torrent = TorrentFile(fileURL: fileURL) {
            enqueue(.file(torrent))
        } else {
            inputErrorMessage = "Не удалось прочитать файл «\(fileURL.lastPathComponent)». Проверьте, что это корректный .torrent файл."
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    public func enqueue(_ item: TorrentInput) {
        didOpenWithItem = true
        if !pendingItems.contains(where: { $0.infoHash.caseInsensitiveCompare(item.infoHash) == .orderedSame }) {
            pendingItems.append(item)
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    public func removeItem(_ item: TorrentInput) {
        let shouldTerminateWhenEmpty = didOpenWithItem
        pendingItems.removeAll { $0.id == item.id }
        if pendingItems.isEmpty && shouldTerminateWhenEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if self.pendingItems.isEmpty && !self.showSettings {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
    }

    public func openTorrentFilePanel() {
        let panel = NSOpenPanel()
        panel.title = "Выберите .torrent файл"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if let torrentUTType = UTType(filenameExtension: "torrent") {
            panel.allowedContentTypes = [torrentUTType]
        }
        if panel.runModal() == .OK {
            for url in panel.urls {
                handleTorrentFileURL(url)
            }
        }
    }
}
