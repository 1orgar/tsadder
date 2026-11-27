import SwiftUI
import AppKit

public struct AddTorrentView: View {
    let item: TorrentInput
    var queuedCount: Int = 1
    var onOpenSettings: (() -> Void)?
    var onClose: (() -> Void)?

    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var appState = AppState.shared

    @State private var editedTitle: String
    @State private var selectedCategory: String
    @State private var isAutoDetectedCategory: Bool
    @State private var posterURL: String
    @State private var didUserCustomizePoster: Bool
    @State private var isAutoSearchingPoster: Bool = false

    @State private var status: AddTorrentStatus = .idle
    @State private var serverHealth: ServerHealthState = .checking
    @State private var existingOnServer: TorrServerTorrentItem?

    @State private var autoCloseTimer: Timer?
    @State private var remainingSeconds: Int = 3
    @State private var isCopiedHash: Bool = false
    @State private var showingPosterPicker: Bool = false
    @State private var posterSearchTask: Task<Void, Never>?
    @State private var serverCheckTask: Task<Void, Never>?

    enum ServerHealthState: Equatable {
        case checking
        case online(String)
        case offline(String)
    }

    public init(
        item: TorrentInput,
        queuedCount: Int = 1,
        onOpenSettings: (() -> Void)? = nil,
        onClose: (() -> Void)? = nil
    ) {
        self.item = item
        self.queuedCount = queuedCount
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose

        let config = SettingsManager.shared.config
        _editedTitle = State(initialValue: item.name)

        let initialPoster = item.initialPosterURL ?? ""
        _posterURL = State(initialValue: initialPoster)
        _didUserCustomizePoster = State(initialValue: !initialPoster.isEmpty)

        if config.autoDetectCategory,
           let detected = PosterSearchService.detectCategory(in: item.name),
           let matched = config.categories.first(where: { $0.caseInsensitiveCompare(detected) == .orderedSame }) {
            _selectedCategory = State(initialValue: matched)
            _isAutoDetectedCategory = State(initialValue: true)
        } else {
            let fallback = config.lastSelectedCategory ?? config.categories.first ?? "Фильмы"
            _selectedCategory = State(initialValue: fallback)
            _isAutoDetectedCategory = State(initialValue: false)
        }
    }

    public init(
        magnetLink: MagnetLink,
        onOpenSettings: (() -> Void)? = nil,
        onClose: (() -> Void)? = nil
    ) {
        self.init(
            item: .magnet(magnetLink),
            queuedCount: 1,
            onOpenSettings: onOpenSettings,
            onClose: onClose
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            headerBar

            Divider()

            // Main Form Content
            HStack(alignment: .top, spacing: 18) {
                // Left: Poster thumbnail preview
                VStack(spacing: 6) {
                    PosterView(
                        posterURL: Binding(
                            get: { posterURL },
                            set: { newVal in
                                posterURL = newVal
                                didUserCustomizePoster = true
                            }
                        ),
                        torrentTitle: editedTitle,
                        isAutoSearching: isAutoSearchingPoster,
                        onSearchRequested: {
                            showingPosterPicker = true
                        }
                    )

                    Button(action: {
                        showingPosterPicker = true
                    }) {
                        Label(
                            posterURL.isEmpty ? "Найти обложку" : "Сменить",
                            systemImage: "photo.badge.magnifyingglass"
                        )
                        .font(.system(size: 10.5))
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(.accentColor)
                }

                // Right: Metadata, Category & Status
                VStack(alignment: .leading, spacing: 13) {
                    // Title Field
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Название")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)

                            Spacer()

                            if existingOnServer != nil {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 10))
                                    Text("Уже на сервере")
                                        .font(.system(size: 10, weight: .medium))
                                }
                                .foregroundColor(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14))
                                .cornerRadius(4)
                            }
                        }

                        TextField("Название торрента", text: $editedTitle)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 13))
                            .onChange(of: editedTitle) { newValue in
                                scheduleDebouncedPosterSearch(for: newValue)
                            }
                    }

                    // Info Badges (Type, Hash, Size, Trackers)
                    metadataBadgesRow

                    // Category Picker
                    CategoryChipPicker(
                        categories: settings.config.categories,
                        selectedCategory: Binding(
                            get: { selectedCategory },
                            set: { newCat in
                                selectedCategory = newCat
                                isAutoDetectedCategory = false
                            }
                        ),
                        isAutoDetected: isAutoDetectedCategory,
                        onAddCategory: { newCat in
                            settings.addCategory(newCat)
                            isAutoDetectedCategory = false
                        }
                    )

                    // Proactive Server Offline Warning (when idle and ping failed)
                    if case .idle = status, case .offline(let reason) = serverHealth {
                        serverOfflineWarningBanner(reason: reason)
                    }

                    // Action / Submission Status Banner
                    StatusBannerView(
                        status: status,
                        onRetry: {
                            submitTorrent(andPlay: false)
                        },
                        onOpenSettings: onOpenSettings,
                        onCancelAutoClose: {
                            cancelAutoClose()
                        },
                        onPlayInPlayer: { hash in
                            cancelAutoClose()
                            playTorrent(hash: hash)
                        }
                    )
                }
            }
            .padding(20)

            Divider()

            // Action Footer
            footerBar
        }
        .frame(width: 570)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            checkServerAndDuplicates()
            if settings.config.autoFetchPosters && posterURL.isEmpty {
                fetchPoster(for: item.name, immediate: true)
            }
        }
        .onChange(of: settings.config.activeProfileID) { _ in
            if case .error = status { status = .idle }
            checkServerAndDuplicates()
        }
        .onChange(of: appState.showSettings) { isShowing in
            if !isShowing {
                // Re-verify connection right after closing Settings modal
                if case .error = status { status = .idle }
                checkServerAndDuplicates()
            }
        }
        .onDisappear {
            autoCloseTimer?.invalidate()
            posterSearchTask?.cancel()
            serverCheckTask?.cancel()
        }
        .sheet(isPresented: $showingPosterPicker) {
            PosterPickerSheet(
                selectedPosterURL: Binding(
                    get: { posterURL },
                    set: { newVal in
                        posterURL = newVal
                        didUserCustomizePoster = true
                    }
                ),
                initialTitle: editedTitle,
                onDismiss: {
                    showingPosterPicker = false
                }
            )
        }
    }

    // MARK: - Subviews

    private var headerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: item.isTorrentFile ? "doc.zipper" : "arrow.down.circle.fill")
                    .font(.system(size: 19))
                    .foregroundColor(.accentColor)

                Text(item.isTorrentFile ? "Загрузка .torrent файла" : "Добавление торрента")
                    .font(.headline)

                if queuedCount > 1 {
                    Text("1 из \(queuedCount)")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15))
                        .cornerRadius(8)
                }
            }

            Spacer()

            // Server Status & Profile Switcher Pill
            serverStatusPill

            if let onOpenSettings = onOpenSettings {
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Настройки подключения (⌘,)")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var serverStatusPill: some View {
        let dotColor: Color = {
            switch serverHealth {
            case .checking: return .orange
            case .online: return .green
            case .offline: return .red
            }
        }()

        let statusSubtitle: String = {
            switch serverHealth {
            case .checking:
                return settings.config.displayHost
            case .online(let ver):
                return ver.count <= 18 ? "\(settings.config.displayHost) · \(ver)" : settings.config.displayHost
            case .offline:
                return "\(settings.config.displayHost) · недоступен"
            }
        }()

        if settings.config.profiles.count > 1 {
            Menu {
                ForEach(settings.config.profiles) { profile in
                    Button(action: {
                        settings.selectProfile(id: profile.id)
                    }) {
                        HStack {
                            Text("\(profile.name) (\(profile.rawServerURL))")
                            if profile.id == settings.config.activeProfileID {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button("Проверить связь заново") {
                    checkServerAndDuplicates()
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 7, height: 7)
                    Text(settings.config.activeProfile.name)
                        .font(.system(size: 11, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(8)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(statusSubtitle)
        } else {
            Button(action: {
                checkServerAndDuplicates()
            }) {
                HStack(spacing: 6) {
                    if case .checking = serverHealth {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7, height: 7)
                    }
                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundColor(dotColor == .red ? .red : .secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(dotColor == .red ? Color.red.opacity(0.1) : Color.secondary.opacity(0.1))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .help("Нажмите для повторной проверки связи с сервером")
        }
    }

    private var metadataBadgesRow: some View {
        HStack(spacing: 8) {
            // BTIH Badge
            HStack(spacing: 4) {
                Text("BTIH:")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
                Text(item.shortHash)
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

            // File Size Badge
            if let sizeStr = item.formattedSize {
                HStack(spacing: 4) {
                    Image(systemName: "internaldrive")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                    Text(sizeStr)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(5)
            }

            // Trackers Count Badge
            if !item.trackers.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                    Text("\(item.trackers.count) трек.")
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
    }

    private func serverOfflineWarningBanner(reason: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "wifi.exclamationmark")
                    .foregroundColor(.red)
                Text("TorrServer недоступен")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.red)
                Spacer()
                Button("Проверить") {
                    checkServerAndDuplicates()
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11))

                if let onOpenSettings = onOpenSettings {
                    Button("Настройки", action: onOpenSettings)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                }
            }

            Text(reason)
                .font(.system(size: 11.5))
                .foregroundColor(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.red.opacity(0.1))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(Color.red.opacity(0.32), lineWidth: 1)
        )
        .cornerRadius(9)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            Button("Отмена") {
                dismissView()
            }
            .keyboardShortcut(.cancelAction)

            Spacer()

            if let webURL = settings.config.normalizedBaseURL {
                Button(action: {
                    NSWorkspace.shared.open(webURL)
                }) {
                    Label("Web UI", systemImage: "safari")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .padding(.trailing, 4)
            }

            Button(action: {
                submitTorrent(andPlay: true)
            }) {
                Label("Смотреть", systemImage: "play.fill")
            }
            .buttonStyle(.bordered)
            .disabled(isSending)
            .help("Добавить в TorrServer и сразу открыть поток в плеере (IINA / VLC)")

            Button(action: {
                submitTorrent(andPlay: false)
            }) {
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
        .padding(.vertical, 13)
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - Logic & Network Actions

    private var isSending: Bool {
        if case .inProgress = status { return true }
        return false
    }

    private func checkServerAndDuplicates() {
        serverCheckTask?.cancel()
        serverHealth = .checking
        let currentConfig = settings.config
        let currentHash = item.infoHash

        serverCheckTask = Task { @MainActor in
            do {
                let version = try await TorrServerClient.shared.testConnection(config: currentConfig, timeout: 3.0)
                guard !Task.isCancelled else { return }
                serverHealth = .online(version)

                // Check if this torrent already exists on the server
                if let existing = try? await TorrServerClient.shared.findExistingTorrent(infoHash: currentHash, config: currentConfig),
                   !Task.isCancelled {
                    existingOnServer = existing
                    if let existingPoster = existing.poster, !existingPoster.isEmpty, posterURL.isEmpty {
                        posterURL = existingPoster
                    }
                    if let existingCat = existing.category, !existingCat.isEmpty {
                        let mappedDisplay = currentConfig.displayCategoryName(for: existingCat)
                        if let matched = currentConfig.categories.first(where: { $0.caseInsensitiveCompare(mappedDisplay) == .orderedSame }) {
                            selectedCategory = matched
                        }
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                serverHealth = .offline(error.localizedDescription)
            }
        }
    }

    private func scheduleDebouncedPosterSearch(for newTitle: String) {
        guard settings.config.autoFetchPosters, !didUserCustomizePoster else { return }
        posterSearchTask?.cancel()
        posterSearchTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled, !didUserCustomizePoster else { return }
            fetchPoster(for: newTitle, immediate: false)
        }
    }

    private func fetchPoster(for queryTitle: String, immediate: Bool) {
        let trimmed = queryTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if immediate {
            posterSearchTask?.cancel()
        }

        isAutoSearchingPoster = true
        posterSearchTask = Task { @MainActor in
            let results = await PosterSearchService.shared.searchPosters(title: trimmed, cleanQuery: true)
            guard !Task.isCancelled else {
                isAutoSearchingPoster = false
                return
            }
            isAutoSearchingPoster = false
            if !didUserCustomizePoster, let best = results.first {
                posterURL = best.posterURL
            }
        }
    }

    private func copyHash() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.infoHash, forType: .string)
        isCopiedHash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            isCopiedHash = false
        }
    }

    private func submitTorrent(andPlay: Bool) {
        autoCloseTimer?.invalidate()
        status = .inProgress("Отправка в TorrServer (\(settings.config.displayHost))...")

        let trimmedTitle = editedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleToSend = trimmedTitle.isEmpty ? item.name : trimmedTitle
        let cleanPoster = posterURL.trimmingCharacters(in: .whitespacesAndNewlines)

        settings.setLastCategory(selectedCategory)

        Task { @MainActor in
            do {
                let addedItem: TorrServerTorrentItem
                switch item {
                case .magnet(let magnet):
                    addedItem = try await TorrServerClient.shared.addTorrent(
                        magnet: magnet.rawURL,
                        title: titleToSend,
                        category: selectedCategory,
                        poster: cleanPoster,
                        config: settings.config
                    )
                case .file(let torrentFile):
                    addedItem = try await TorrServerClient.shared.uploadTorrentFile(
                        torrentFile: torrentFile,
                        title: titleToSend,
                        category: selectedCategory,
                        poster: cleanPoster,
                        config: settings.config
                    )
                }

                serverHealth = .online("OK")

                if andPlay {
                    status = .inProgress("Открытие потока в плеере...")
                    try? await TorrServerClient.shared.openPlaylistInPlayer(
                        hash: addedItem.hash,
                        title: titleToSend,
                        config: settings.config
                    )
                    dismissView()
                    return
                }

                if settings.config.autoCloseEnabled {
                    remainingSeconds = settings.config.autoCloseDelaySeconds
                    status = .success(
                        message: "Торрент добавлен в TorrServer",
                        hash: addedItem.hash,
                        remainingSeconds: remainingSeconds
                    )
                    startAutoCloseTimer(hash: addedItem.hash)
                } else {
                    status = .success(
                        message: "Торрент добавлен в TorrServer",
                        hash: addedItem.hash,
                        remainingSeconds: nil
                    )
                }
            } catch {
                serverHealth = .offline(error.localizedDescription)
                status = .error(message: error.localizedDescription)
            }
        }
    }

    private func playTorrent(hash: String) {
        let titleToUse = editedTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? item.name : editedTitle
        Task { @MainActor in
            try? await TorrServerClient.shared.openPlaylistInPlayer(
                hash: hash,
                title: titleToUse,
                config: settings.config
            )
            dismissView()
        }
    }

    private func startAutoCloseTimer(hash: String) {
        autoCloseTimer?.invalidate()
        guard remainingSeconds > 0 else {
            dismissView()
            return
        }

        autoCloseTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            DispatchQueue.main.async {
                // Pause auto-close while user has a modal sheet open
                guard !AppState.shared.showSettings && !showingPosterPicker else {
                    return
                }
                remainingSeconds -= 1
                if remainingSeconds <= 0 {
                    timer.invalidate()
                    dismissView()
                } else {
                    status = .success(
                        message: "Торрент добавлен в TorrServer",
                        hash: hash,
                        remainingSeconds: remainingSeconds
                    )
                }
            }
        }
    }

    private func cancelAutoClose() {
        autoCloseTimer?.invalidate()
        autoCloseTimer = nil
        if case .success(let msg, let hash, _) = status {
            status = .success(message: msg, hash: hash, remainingSeconds: nil)
        }
    }

    private func dismissView() {
        autoCloseTimer?.invalidate()
        autoCloseTimer = nil
        if let onClose = onClose {
            onClose()
        } else {
            NSApp.keyWindow?.close()
        }
    }
}
