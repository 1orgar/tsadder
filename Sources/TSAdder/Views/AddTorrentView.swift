import SwiftUI
import AppKit

public struct AddTorrentView: View {
    let magnetLink: MagnetLink
    var onOpenSettings: (() -> Void)?
    var onClose: (() -> Void)?

    @ObservedObject private var settings = SettingsManager.shared

    @State private var editedTitle: String
    @State private var selectedCategory: String
    @State private var posterURL: String
    @State private var status: AddTorrentStatus = .idle
    @State private var autoCloseTimer: Timer?
    @State private var remainingSeconds: Int = 3
    @State private var isCopiedHash: Bool = false
    @State private var showingPosterPicker: Bool = false

    public init(
        magnetLink: MagnetLink,
        onOpenSettings: (() -> Void)? = nil,
        onClose: (() -> Void)? = nil
    ) {
        self.magnetLink = magnetLink
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose
        _editedTitle = State(initialValue: magnetLink.name)
        _selectedCategory = State(initialValue: SettingsManager.shared.config.lastSelectedCategory ?? SettingsManager.shared.config.categories.first ?? "Фильмы")
        _posterURL = State(initialValue: magnetLink.posterURL ?? "")
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.accentColor)

                    Text("Добавление торрента")
                        .font(.headline)
                }

                Spacer()

                if let onOpenSettings = onOpenSettings {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Настройки сервера")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)

            Divider()

            // Content Area with Poster & Form
            HStack(alignment: .top, spacing: 18) {
                // Left: Poster thumbnail preview with drop & search support
                VStack(spacing: 6) {
                    PosterView(
                        posterURL: $posterURL,
                        torrentTitle: editedTitle,
                        onSearchRequested: {
                            showingPosterPicker = true
                        }
                    )

                    Button(action: {
                        showingPosterPicker = true
                    }) {
                        Label(posterURL.isEmpty ? "Найти обложку" : "Сменить", systemImage: "photo.badge.magnifyingglass")
                            .font(.system(size: 10))
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(.accentColor)
                }

                // Right: Fields & Pickers
                VStack(alignment: .leading, spacing: 14) {
                    // Title Field
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Название")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)

                        TextField("Название торрента", text: $editedTitle)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 13))
                    }

                    // Info Badges (Hash & Trackers)
                    HStack(spacing: 10) {
                        // Hash Badge
                        HStack(spacing: 4) {
                            Text("BTIH:")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(magnetLink.shortHash)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.primary)

                            Button(action: copyHash) {
                                Image(systemName: isCopiedHash ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 9))
                                    .foregroundColor(isCopiedHash ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Скопировать полный хэш")
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(5)

                        // Trackers Count
                        if !magnetLink.trackers.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                Text("\(magnetLink.trackers.count) трек.")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.secondary.opacity(0.1))
                            .cornerRadius(5)
                        }

                        Spacer()
                    }

                    // Category Picker
                    CategoryChipPicker(
                        categories: settings.config.categories,
                        selectedCategory: $selectedCategory,
                        onAddCategory: { newCat in
                            settings.addCategory(newCat)
                        }
                    )

                    // Status Banner
                    StatusBannerView(
                        status: status,
                        onRetry: {
                            addTorrentToTorrServer()
                        },
                        onOpenSettings: onOpenSettings,
                        onCancelAutoClose: {
                            cancelAutoClose()
                        }
                    )
                }
            }
            .padding(20)

            Spacer()

            Divider()

            // Action Footer
            HStack {
                Button("Отмена") {
                    dismissView()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                if let webURL = settings.config.normalizedBaseURL {
                    Button(action: {
                        NSWorkspace.shared.open(webURL)
                    }) {
                        Label("TorrServer Web", systemImage: "safari")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.secondary)
                    .padding(.trailing, 8)
                }

                Button(action: addTorrentToTorrServer) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                        Text("Добавить в TorrServer")
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(isSending)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 550, height: 410)
        .onAppear {
            autoFetchPosterIfEmpty()
        }
        .onDisappear {
            autoCloseTimer?.invalidate()
        }
        .sheet(isPresented: $showingPosterPicker) {
            PosterPickerSheet(
                selectedPosterURL: $posterURL,
                initialTitle: editedTitle,
                onDismiss: {
                    showingPosterPicker = false
                }
            )
        }
    }

    private var isSending: Bool {
        if case .inProgress = status { return true }
        return false
    }

    private func autoFetchPosterIfEmpty() {
        guard posterURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Task { @MainActor in
            let results = await PosterSearchService.shared.searchPosters(title: magnetLink.name)
            if let first = results.first, self.posterURL.isEmpty {
                self.posterURL = first.posterURL
            }
        }
    }

    private func copyHash() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(magnetLink.infoHash, forType: .string)
        isCopiedHash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            isCopiedHash = false
        }
    }

    private func addTorrentToTorrServer() {
        status = .inProgress("Отправка в TorrServer...")

        let titleToSend = editedTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? magnetLink.name
            : editedTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        settings.setLastCategory(selectedCategory)

        Task { @MainActor in
            do {
                try await TorrServerClient.shared.addTorrent(
                    magnet: magnetLink.rawURL,
                    title: titleToSend,
                    category: selectedCategory,
                    poster: posterURL.trimmingCharacters(in: .whitespacesAndNewlines),
                    config: settings.config
                )

                if settings.config.autoCloseEnabled {
                    remainingSeconds = settings.config.autoCloseDelaySeconds
                    status = .success(message: "Торрент успешно добавлен в TorrServer", remainingSeconds: remainingSeconds)
                    startAutoCloseTimer()
                } else {
                    status = .success(message: "Торрент успешно добавлен в TorrServer", remainingSeconds: nil)
                }
            } catch {
                status = .error(message: error.localizedDescription)
            }
        }
    }

    private func startAutoCloseTimer() {
        autoCloseTimer?.invalidate()
        guard remainingSeconds > 0 else {
            dismissView()
            return
        }

        autoCloseTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [self] timer in
            DispatchQueue.main.async {
                self.remainingSeconds -= 1
                if self.remainingSeconds <= 0 {
                    timer.invalidate()
                    self.dismissView()
                } else {
                    self.status = .success(
                        message: "Торрент успешно добавлен в TorrServer",
                        remainingSeconds: self.remainingSeconds
                    )
                }
            }
        }
    }

    private func cancelAutoClose() {
        autoCloseTimer?.invalidate()
        autoCloseTimer = nil
        status = .success(message: "Торрент успешно добавлен в TorrServer", remainingSeconds: nil)
    }

    private func dismissView() {
        autoCloseTimer?.invalidate()
        if let onClose = onClose {
            onClose()
        } else {
            NSApp.keyWindow?.close()
        }
    }
}
