import SwiftUI
import AppKit

public struct SettingsView: View {
    @ObservedObject private var settings = SettingsManager.shared

    @State private var serverURL: String = ""
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var categories: [String] = []
    @State private var newCategoryName: String = ""
    @State private var autoCloseEnabled: Bool = true
    @State private var autoCloseDelaySeconds: Int = 3

    @State private var testStatus: ConnectionTestStatus = .idle
    @State private var isDefaultHandler: Bool = false
    @State private var activeTab: SettingsTab = .connection

    var onClose: (() -> Void)?

    public init(onClose: (() -> Void)? = nil) {
        self.onClose = onClose
    }

    enum SettingsTab: String, CaseIterable {
        case connection = "Подключение"
        case categories = "Категории"
        case behavior = "Поведение"

        var iconName: String {
            switch self {
            case .connection: return "network"
            case .categories: return "folder.badge.gearshape"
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
            // Header / Tab Selector
            HStack(spacing: 12) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    Button(action: {
                        activeTab = tab
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: tab.iconName)
                            Text(tab.rawValue)
                        }
                        .font(.system(size: 13, weight: activeTab == tab ? .semibold : .regular))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(activeTab == tab ? Color.accentColor.opacity(0.15) : Color.clear)
                        .foregroundColor(activeTab == tab ? .accentColor : .secondary)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            // Tab Content
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch activeTab {
                    case .connection:
                        connectionTab
                    case .categories:
                        categoriesTab
                    case .behavior:
                        behaviorTab
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer
            HStack {
                Button("Сбросить по умолчанию") {
                    resetToDefaults()
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .font(.system(size: 12))

                Spacer()

                Button("Закрыть") {
                    saveSettings()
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
            .padding(.vertical, 14)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 500, height: 420)
        .onAppear {
            loadFromSettings()
            checkDefaultHandler()
        }
    }

    // MARK: - Tabs

    private var connectionTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("URL сервера TorrServer")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)

                TextField("http://127.0.0.1:8090", text: $serverURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))

                Text("Укажите IP-адрес или домен и порт вашего TorrServer MatriX")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Авторизация (Basic Auth, если включена)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Логин")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        TextField("Не обязательно", text: $username)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Пароль")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        SecureField("Не обязательно", text: $password)
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }

            Divider()

            // Test Connection Section
            HStack(spacing: 12) {
                Button(action: testConnection) {
                    HStack(spacing: 6) {
                        if case .testing = testStatus {
                            ProgressView()
                                .scaleEffect(0.6)
                                .frame(width: 12, height: 12)
                        } else {
                            Image(systemName: "bolt.horizontal.fill")
                        }
                        Text("Проверить подключение")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || testStatus == .testing)

                if let url = buildConfig().normalizedBaseURL {
                    Button(action: {
                        NSWorkspace.shared.open(url)
                    }) {
                        Label("Открыть Web-интерфейс", systemImage: "safari")
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.accentColor)
                    .font(.system(size: 12))
                }
            }

            // Connection Test Result
            switch testStatus {
            case .idle:
                EmptyView()
            case .testing:
                Text("Проверка связи с сервером...")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            case .success(let ver):
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Успешно: \(ver)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.green)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.green.opacity(0.1))
                .cornerRadius(6)
            case .failure(let err):
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.red.opacity(0.1))
                .cornerRadius(6)
            }
        }
    }

    private var categoriesTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Список категорий торрентов")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)

            // Add Category Field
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

            // Category List Box
            List {
                ForEach(categories, id: \.self) { cat in
                    HStack {
                        Image(systemName: "tag.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        Text(cat)
                            .font(.system(size: 13))
                        Spacer()
                        Button(action: {
                            categories.removeAll { $0 == cat }
                            saveSettings()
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
                    categories.remove(atOffsets: offsets)
                    saveSettings()
                }
            }
            .frame(height: 170)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
        }
    }

    private var behaviorTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Default Handler Section
            VStack(alignment: .leading, spacing: 8) {
                Text("Интеграция с системой")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Обработчик magnet-ссылок")
                            .font(.system(size: 13, weight: .medium))
                        Text(isDefaultHandler ? "TSAdder назначен приложением по умолчанию" : "TSAdder не назначен обработчиком по умолчанию")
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
            }

            Divider()

            // Auto-Close Section
            VStack(alignment: .leading, spacing: 10) {
                Text("Автозакрытие окна")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)

                Toggle("Закрывать окно после успешного добавления", isOn: $autoCloseEnabled)
                    .font(.system(size: 13))
                    .onChange(of: autoCloseEnabled) { _ in saveSettings() }

                if autoCloseEnabled {
                    HStack {
                        Text("Задержка перед закрытием:")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)

                        Picker("", selection: $autoCloseDelaySeconds) {
                            Text("1 секунда").tag(1)
                            Text("2 секунды").tag(2)
                            Text("3 секунды").tag(3)
                            Text("5 секунд").tag(5)
                        }
                        .pickerStyle(.menu)
                        .frame(width: 140)
                        .onChange(of: autoCloseDelaySeconds) { _ in saveSettings() }
                    }
                    .padding(.leading, 20)
                }
            }
        }
    }

    // MARK: - Actions

    private func loadFromSettings() {
        let conf = settings.config
        self.serverURL = conf.rawServerURL
        self.username = conf.username
        self.password = conf.password
        self.categories = conf.categories
        self.autoCloseEnabled = conf.autoCloseEnabled
        self.autoCloseDelaySeconds = conf.autoCloseDelaySeconds
    }

    private func buildConfig() -> TorrServerConfig {
        TorrServerConfig(
            rawServerURL: serverURL,
            username: username,
            password: password,
            categories: categories,
            lastSelectedCategory: settings.config.lastSelectedCategory,
            autoCloseEnabled: autoCloseEnabled,
            autoCloseDelaySeconds: autoCloseDelaySeconds
        )
    }

    private func saveSettings() {
        settings.config = buildConfig()
    }

    private func resetToDefaults() {
        settings.config = .default
        loadFromSettings()
    }

    private func addNewCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !categories.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            categories.append(trimmed)
            newCategoryName = ""
            saveSettings()
        }
    }

    private func checkDefaultHandler() {
        isDefaultHandler = DefaultAppHelper.shared.isDefaultMagnetHandler()
    }

    private func setDefaultHandler() {
        DefaultAppHelper.shared.setDefaultMagnetHandler()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            checkDefaultHandler()
        }
    }

    private func testConnection() {
        saveSettings()
        testStatus = .testing
        let conf = buildConfig()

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
