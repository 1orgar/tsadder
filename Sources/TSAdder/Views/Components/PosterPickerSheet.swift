import SwiftUI

public struct PosterPickerSheet: View {
    @Binding var selectedPosterURL: String
    @State private var searchQuery: String
    @State private var isSearching: Bool = false
    @State private var searchResults: [PosterResult] = []
    @State private var customURL: String = ""

    var onDismiss: () -> Void

    public init(
        selectedPosterURL: Binding<String>,
        initialTitle: String,
        onDismiss: @escaping () -> Void
    ) {
        self._selectedPosterURL = selectedPosterURL
        let cleaned = PosterSearchService.shared.cleanTitleForSearch(initialTitle)
        self._searchQuery = State(initialValue: cleaned.isEmpty ? initialTitle : cleaned)
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header & Search Field
            VStack(spacing: 12) {
                HStack {
                    Text("Выбор обложки / миниатюры")
                        .font(.headline)
                    Spacer()
                    Button("Закрыть", action: onDismiss)
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)

                    TextField("Поиск фильма, сериала или передачи...", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            performSearch()
                        }

                    if !searchQuery.isEmpty {
                        Button(action: { searchQuery = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button("Найти", action: performSearch)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
                }
                .padding(8)
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(8)
            }
            .padding(16)

            Divider()

            // Results Content
            ScrollView {
                if isSearching {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Поиск вариантов постеров...")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 180)
                } else if searchResults.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "film")
                            .font(.system(size: 32))
                            .foregroundColor(.secondary)
                        Text("Обложек не найдено")
                            .font(.system(size: 13, weight: .medium))
                        Text("Попробуйте изменить поисковый запрос или вставьте прямую ссылку ниже")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 180)
                    .padding(20)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90, maximum: 110), spacing: 12)], spacing: 12) {
                        ForEach(searchResults) { result in
                            PosterCard(
                                result: result,
                                isSelected: selectedPosterURL == result.posterURL,
                                onSelect: {
                                    selectedPosterURL = result.posterURL
                                    onDismiss()
                                }
                            )
                        }
                    }
                    .padding(16)
                }
            }

            Divider()

            // Direct URL Input Footer
            VStack(alignment: .leading, spacing: 6) {
                Text("Или укажите прямую ссылку на картинку:")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                HStack(spacing: 8) {
                    TextField("https://.../poster.jpg", text: $customURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))

                    Button("Применить") {
                        let trimmed = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            selectedPosterURL = trimmed
                            onDismiss()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(customURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(14)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 480, height: 420)
        .onAppear {
            performSearch()
        }
    }

    private func performSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        isSearching = true
        Task { @MainActor in
            let results = await PosterSearchService.shared.searchPosters(title: query)
            self.searchResults = results
            self.isSearching = false
        }
    }
}

struct PosterCard: View {
    let result: PosterResult
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 4) {
                if let url = URL(string: result.previewURL) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ZStack {
                                Color.secondary.opacity(0.15)
                                ProgressView().scaleEffect(0.6)
                            }
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
                            Color.secondary.opacity(0.2)
                        @unknown default:
                            Color.secondary.opacity(0.2)
                        }
                    }
                    .frame(width: 90, height: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isSelected ? Color.accentColor : (isHovering ? Color.secondary.opacity(0.5) : Color.clear), lineWidth: isSelected ? 3 : 1)
                    )
                }

                Text(result.title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .foregroundColor(.primary)

                if let year = result.year {
                    Text(year)
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
