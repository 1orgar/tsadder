import SwiftUI
import AppKit

public struct SettingsView: View {
    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var appState = AppState.shared

    @State private var newCategoryName: String = ""
    @State private var newProfileName: String = ""
    @State private var isAddingProfile: Bool = false

    @State private var testStatus: ConnectionTestStatus = .idle
    @State private var isDefaultHandler: Bool = false
    @State private var defaultHandlerError: String?
    @State private var clipboardMagnet: MagnetLink?
    @State private var activeTab: SettingsTab = .connection

    var onClose: (() -> Void)?

    public init(onClose: (() -> Void)? = nil) {
        self.onClose = onClose
    }

    enum SettingsTab: String, CaseIterable {
        case connection = "Подключение"
        case categories = "Категории"
        case posters = "Обложки"
        case behavior = "Поведение"

        var iconName: String {
            switch self {
            case .connection: return "network"
            case .categories: return "folder.badge.gearshape"
            case .posters: return "photo.on.rectangle.angled"
            case .behavior: return "gearshape.2"
            }
        }
    }

    enum ConnectionTestStatus: Equatable {
        case idle
        case testing
        case success(String)
        case failure(String)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Clipboard Magnet Quick-Add Bar (only when launched standalone)
            if appState.pendingItems.isEmpty, let magnet = clipboardMagnet {
                HStack(spacing: 10) {
                    Image(systemName: "link.badge.plus")
                        .foregroundColor(.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("В буфере обмена найдена magnet-ссылка")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(magnet.name)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Добавить") {
                        settings.save()
                        appState.enqueue(.magnet(magnet))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button(action: { clipboardMagnet = nil }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(Color.accentColor.opacity(0.1))

                Divider()
            }

            // Header / Tab Selector
            HStack(spacing: 8) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    Button(action: {
                        activeTab = tab
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: tab.iconName)
                            Text(tab.rawValue)
                        }
                        .font(.system(size: 12.5, weight: activeTab == tab ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(activeTab == tab ? Color.accentColor.opacity(0.15) : Color.clear)
                        .foregroundColor(activeTab == tab ? .accentColor : .secondary)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 11)

            Divider()

            // Tab Content
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch activeTab {
                    case .connection:
                        connectionTab
                    case .categories:
                        categoriesTab
                    case .posters:
                        postersTab
                    case .behavior:
                        behaviorTab
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer
            HStack(spacing: 12) {
                Button("Сбросить по умолчанию") {
                    settings.config = .default
                    testStatus = .idle
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .font(.system(size: 12))

                if appState.pendingItems.isEmpty {
                    Button(action: {
                        settings.save()
                        appState.openTorrentFilePanel()
                    }) {
                        Label("Открыть .torrent...", systemImage: "doc.badge.plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Spacer()

                Button("Готово") {
                    settings.save()
                    if let onClose = onClose {
                        onClose()
                    } else {
                        NSApp.keyWindow?.close()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 540, height: 470)
        .onAppear {
            checkDefaultHandler()
            checkClipboardForMagnet()
        }
        .onDisappear {
            settings.save()
        }
    }

    // MARK: - Connection Tab

    private var connectionTab: some View {
        VStack(alignment: .leading, spacing: 15) {
            // Server Profile Picker
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Профиль сервера")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.secondary)

                    Spacer()

                    if isAddingProfile {
                        HStack(spacing: 6) {
                            TextField("Имя (напр. Дача)", text: $newProfileName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                                .controlSize(.small)
                                .onSubmit { createNewProfile() }

                            Button("Создать", action: createNewProfile)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)

                            Button("Отмена") {
                                isAddingProfile = false
                                newProfileName = ""
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Button(action: { isAddingProfile = true }) {
                                Label("Добавить сервер", systemImage: "plus")
                                    .font(.system(size: 11.5))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            if settings.config.profiles.count > 1 {
                                Button(role: .destructive, action: {
                                    settings.removeProfile(id: settings.config.activeProfileID)
                                    testStatus = .idle
                                }) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11.5))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .help("Удалить текущий профиль сервера")
                            }
                        }
                    }
                }

                HStack(spacing: 10) {
                    if settings.config.profiles.count > 1 {
                        Picker("", selection: $settings.config.activeProfileID) {
                            ForEach(settings.config.profiles) { profile in
                                Text(profile.name).tag(profile.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                        .onChange(of: settings.config.activeProfileID) { _ in
                            testStatus = .idle
                        }
                    }

                    TextField("Название профиля", text: activeProfileNameBinding)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12.5))
                }
            }

            // Server URL
            VStack(alignment: .leading, spacing: 5) {
                Text("Адрес сервера TorrServer")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.secondary)

                TextField("http://192.168.1.50:8090", text: $settings.config.rawServerURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                    .onSubmit { testConnection() }
                    .onChange(of: settings.config.rawServerURL) { _ in
                        if testStatus != .idle { testStatus = .idle }
                    }

                Text("Укажите IP или домен и порт TorrServer MatriX (обычно 8090)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            // Auth Credentials (stored securely in Keychain)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Text("Авторизация Basic Auth")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.secondary)
                    Image(systemName: "lock.shield")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .help("Пароль безопасно хранится в Связке ключей macOS (Keychain)")
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Логин")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        TextField("Не обязательно", text: $settings.config.username)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Пароль")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        SecureField("Не обязательно", text: $settings.config.password)
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }

            Divider()

            // Connection Test Controls & Immediate Visible Status
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Button(action: testConnection) {
                        HStack(spacing: 6) {
                            if case .testing = testStatus {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "bolt.horizontal.fill")
                            }
                            Text("Проверить подключение")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        settings.config.rawServerURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        testStatus == .testing
                    )

                    if let url = settings.config.normalizedBaseURL {
                        Button(action: {
                            NSWorkspace.shared.open(url)
                        }) {
                            Label("Открыть Web UI", systemImage: "safari")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                switch testStatus {
                case .idle:
                    EmptyView()
                case .testing:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Подключение к \(settings.config.displayHost)...")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                case .success(let ver):
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Связь установлена: \(ver)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.green.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.green.opacity(0.3), lineWidth: 1))
                    .cornerRadius(8)
                case .failure(let err):
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text(err)
                            .font(.system(size: 12))
                            .foregroundColor(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.red.opacity(0.3), lineWidth: 1))
                    .cornerRadius(8)
                }
            }
        }
    }

    // MARK: - Categories Tab

    private var categoriesTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Автоматически определять категорию по названию раздачи", isOn: $settings.config.autoDetectCategory)
                    .font(.system(size: 12.5))

                Toggle("Использовать системные ключи TorrServer (movie, tv, music, other)", isOn: $settings.config.useNativeCategoryKeys)
                    .font(.system(size: 12.5))

                Text("Системные ключи позволяют торрентам попадать в стандартные вкладки «Фильмы» и «Сериалы» в Web UI TorrServer и Lampa, а также включают отслеживание серий.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            Text("Список категорий")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(.secondary)

            HStack(spacing: 8) {
                TextField("Новая категория (например, Документальные)", text: $newCategoryName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        addNewCategory()
                    }

                Button("Добавить", action: addNewCategory)
                    .buttonStyle(.borderedProminent)
                    .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            List {
                ForEach(settings.config.categories, id: \.self) { cat in
                    HStack {
                        Image(systemName: "tag.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        Text(cat)
                            .font(.system(size: 13))

                        if settings.config.useNativeCategoryKeys {
                            let apiKey = settings.config.resolveAPICategory(for: cat)
                            if apiKey != cat {
                                Text("→ \(apiKey)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                        }

                        Spacer()
                        Button(action: {
                            settings.removeCategory(cat)
                        }) {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Удалить категорию")
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { offsets in
                    settings.removeCategory(at: offsets)
                }
            }
            .frame(height: 160)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
        }
    }

    // MARK: - Posters Tab

    private var postersTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("Автоматически искать обложку при открытии торрента", isOn: $settings.config.autoFetchPosters)
                .font(.system(size: 13, weight: .medium))

            Text("По умолчанию TSAdder ищет постеры без ключей одновременно в IMDb, Apple TV и TVMaze (с автоматическим переводом русских названий через Wikipedia).")
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Ключ Кинопоиск API Unofficial (не обязательно)")
                    .font(.system(size: 12.5, weight: .medium))
                SecureField("X-API-KEY с kinopoiskapiunofficial.tech", text: $settings.config.kinopoiskApiKey)
                    .textFieldStyle(.roundedBorder)
                Text("Бесплатный токен с kinopoiskapiunofficial.tech даёт 100% точные русскоязычные постеры для отечественных и зарубежных фильмов, сериалов и аниме.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Ключ TMDB API (не обязательно)")
                    .font(.system(size: 12.5, weight: .medium))
                SecureField("API Key v3 или Read Access Token v4", text: $settings.config.tmdbApiKey)
                    .textFieldStyle(.roundedBorder)
                Text("Дополнительный источник постеров TheMovieDB (требует доступности api.themoviedb.org).")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Behavior Tab

    private var behaviorTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Интеграция с macOS")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.secondary)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Обработчик magnet-ссылок по умолчанию")
                            .font(.system(size: 13, weight: .medium))
                        Text(
                            isDefaultHandler
                                ? "TSAdder открывает все magnet-ссылки в системе"
                                : "Назначьте TSAdder для перехвата ссылок из браузеров и мессенджеров"
                        )
                        .font(.system(size: 11))
                        .foregroundColor(isDefaultHandler ? .green : .secondary)
                    }

                    Spacer()

                    Button(action: setDefaultHandler) {
                        Text(isDefaultHandler ? "Назначено" : "Сделать по умолчанию")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDefaultHandler)
                }
                .padding(12)
                .background(Color.secondary.opacity(0.08))
                .cornerRadius(8)

                if let err = defaultHandlerError {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundColor(.red)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Автозакрытие окна")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.secondary)

                Toggle("Закрывать приложение после успешного добавления", isOn: $settings.config.autoCloseEnabled)
                    .font(.system(size: 13))

                if settings.config.autoCloseEnabled {
                    HStack {
                        Text("Задержка перед закрытием:")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)

                        Picker("", selection: $settings.config.autoCloseDelaySeconds) {
                            Text("1 секунда").tag(1)
                            Text("2 секунды").tag(2)
                            Text("3 секунды").tag(3)
                            Text("5 секунд").tag(5)
                        }
                        .pickerStyle(.menu)
                        .frame(width: 140)
                    }
                    .padding(.leading, 20)
                }
            }
        }
    }

    // MARK: - Helpers & Actions

    private var activeProfileNameBinding: Binding<String> {
        Binding(
            get: { settings.config.activeProfile.name },
            set: { newName in
                settings.config.activeProfile.name = newName
            }
        )
    }

    private func createNewProfile() {
        let name = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = settings.addProfile(name: name.isEmpty ? "Новый сервер" : name)
        newProfileName = ""
        isAddingProfile = false
        testStatus = .idle
    }

    private func addNewCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        settings.addCategory(trimmed)
        newCategoryName = ""
    }

    private func checkDefaultHandler() {
        isDefaultHandler = DefaultAppHelper.shared.isDefaultMagnetHandler()
    }

    private func setDefaultHandler() {
        defaultHandlerError = nil
        Task { @MainActor in
            do {
                try await DefaultAppHelper.shared.setDefaultMagnetHandler()
                checkDefaultHandler()
            } catch {
                defaultHandlerError = "Не удалось назначить обработчик: \(error.localizedDescription)"
                checkDefaultHandler()
            }
        }
    }

    private func checkClipboardForMagnet() {
        guard appState.pendingItems.isEmpty,
              let raw = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.lowercased().hasPrefix("magnet:?"),
              let magnet = MagnetLink(urlString: raw) else {
            clipboardMagnet = nil
            return
        }
        clipboardMagnet = magnet
    }

    private func testConnection() {
        settings.save()
        testStatus = .testing
        let conf = settings.config

        Task { @MainActor in
            do {
                let ver = try await TorrServerClient.shared.testConnection(config: conf)
                testStatus = .success(ver)
            } catch {
                testStatus = .failure(error.localizedDescription)
            }
        }
    }
}
