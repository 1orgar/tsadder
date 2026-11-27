import SwiftUI
import AppKit

public struct PosterPickerSheet: View {
    @Binding var selectedPosterURL: String
    @State private var searchQuery: String
    @State private var isSearching: Bool = false
    @State private var searchResults: [PosterResult] = []
    @State private var customURL: String = ""

    private let rawInitialTitle: String
    var onDismiss: () -> Void

    public init(
        selectedPosterURL: Binding<String>,
        initialTitle: String,
        onDismiss: @escaping () -> Void
    ) {
        self._selectedPosterURL = selectedPosterURL
        self.rawInitialTitle = initialTitle
        let parsed = PosterSearchService.shared.parseTorrentTitle(initialTitle)
        let bestInitial = parsed.originalTitle ?? parsed.primaryTitle
        self._searchQuery = State(initialValue: bestInitial.isEmpty ? initialTitle : bestInitial)
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header & Search Field
            VStack(spacing: 12) {
                HStack {
                    Text("Поиск обложки")
                        .font(.headline)
                    Spacer()

                    Button(action: pasteFromClipboard) {
                        Label("Вставить из буфера", systemImage: "doc.on.clipboard")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Закрыть", action: onDismiss)
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                        .padding(.leading, 6)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)

                    TextField("Название фильма, сериала или аниме (лучше в оригинале или на русском)...", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            performManualSearch()
                        }

                    if !searchQuery.isEmpty {
                        Button(action: { searchQuery = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button("Найти", action: performManualSearch)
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
                        Text("Поиск постеров (IMDb, Apple TV, TVMaze)...")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 210)
                } else if searchResults.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "film")
                            .font(.system(size: 32))
                            .foregroundColor(.secondary)
                        Text("Обложек не найдено")
                            .font(.system(size: 13, weight: .medium))
                        Text("Попробуйте ввести оригинальное название или вставить картинку / ссылку ниже")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 210)
                    .padding(20)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 98, maximum: 115), spacing: 12)], spacing: 14) {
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
                        .onSubmit {
                            applyCustomURL()
                        }

                    Button("Применить", action: applyCustomURL)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(customURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(14)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 520, height: 460)
        .onAppear {
            performInitialSearch()
        }
    }

    private func performInitialSearch() {
        isSearching = true
        Task { @MainActor in
            let results = await PosterSearchService.shared.searchPosters(title: rawInitialTitle, cleanQuery: true)
            self.searchResults = results
            self.isSearching = false
        }
    }

    private func performManualSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        isSearching = true
        Task { @MainActor in
            // Pass cleanQuery: false so manual user input is NEVER mangled!
            let results = await PosterSearchService.shared.searchPosters(title: query, cleanQuery: false)
            self.searchResults = results
            self.isSearching = false
        }
    }

    private func applyCustomURL() {
        let trimmed = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        selectedPosterURL = trimmed
        onDismiss()
    }

    private func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let images = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let firstImg = images.first,
           let dataURI = ImageDataHelper.makePosterDataURI(from: firstImg) {
            selectedPosterURL = dataURI
            onDismiss()
            return
        }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           (str.hasPrefix("http://") || str.hasPrefix("https://") || str.hasPrefix("data:image")) {
            selectedPosterURL = str
            onDismiss()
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
                ZStack(alignment: .topTrailing) {
                    if let url = URL(string: result.previewURL) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .empty:
                                ZStack {
                                    Color.secondary.opacity(0.15)
                                    ProgressView().controlSize(.small)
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
                        .frame(width: 98, height: 144)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(
                                    isSelected ? Color.accentColor : (isHovering ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.2)),
                                    lineWidth: isSelected ? 2.5 : 1
                                )
                        )
                    }

                    if !result.source.isEmpty {
                        Text(result.source)
                            .font(.system(size: 8, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                            .padding(4)
                    }
                }

                Text(result.title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                    .foregroundColor(.primary)

                if let year = result.year {
                    Text(year)
                        .font(.system(size: 9.5))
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
