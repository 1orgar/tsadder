import SwiftUI
import AppKit
import UniformTypeIdentifiers

public struct PosterView: View {
    @Binding var posterURL: String
    let torrentTitle: String
    var onSearchRequested: () -> Void

    @State private var isHovering: Bool = false
    @State private var isTargetedForDrop: Bool = false
    @State private var showingManualURLSheet: Bool = false
    @State private var manualURLInput: String = ""

    public init(
        posterURL: Binding<String>,
        torrentTitle: String,
        onSearchRequested: @escaping () -> Void
    ) {
        self._posterURL = posterURL
        self.torrentTitle = torrentTitle
        self.onSearchRequested = onSearchRequested
    }

    public var body: some View {
        ZStack {
            // Background / Image
            if !posterURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let url = URL(string: posterURL.trimmingCharacters(in: .whitespacesAndNewlines)) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ZStack {
                            Color.secondary.opacity(0.15)
                            ProgressView()
                                .scaleEffect(0.7)
                        }
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        fallbackPlaceholder(isError: true)
                    @unknown default:
                        fallbackPlaceholder()
                    }
                }
            } else {
                fallbackPlaceholder()
            }

            // Hover Controls Overlay
            if isHovering || isTargetedForDrop {
                ZStack {
                    Color.black.opacity(0.65)

                    VStack(spacing: 8) {
                        Button(action: onSearchRequested) {
                            Label("Поиск", systemImage: "magnifyingglass")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.2))
                                .foregroundColor(.white)
                                .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        Button(action: {
                            manualURLInput = posterURL
                            showingManualURLSheet = true
                        }) {
                            Label("URL", systemImage: "link")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.2))
                                .foregroundColor(.white)
                                .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        if !posterURL.isEmpty {
                            Button(action: {
                                posterURL = ""
                            }) {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundColor(.red.opacity(0.9))
                            }
                            .buttonStyle(.plain)
                            .help("Удалить обложку")
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(width: 100, height: 145)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isTargetedForDrop ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: isTargetedForDrop ? 2 : 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 4, x: 0, y: 2)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onDrop(of: [.url, .utf8PlainText, .fileURL], isTargeted: $isTargetedForDrop) { providers in
            handleDrop(providers: providers)
        }
        .sheet(isPresented: $showingManualURLSheet) {
            manualURLView
        }
    }

    private func fallbackPlaceholder(isError: Bool = false) -> some View {
        ZStack {
            Color.secondary.opacity(0.12)

            VStack(spacing: 6) {
                Image(systemName: isError ? "photo.badge.exclamationmark" : "photo.on.rectangle.angled")
                    .font(.system(size: 24))
                    .foregroundColor(.secondary)

                Text(isError ? "Не загрузилась" : "Обложка")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)

                Text("Нажмите для поиска")
                    .font(.system(size: 8))
                    .foregroundColor(.secondary.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onSearchRequested()
        }
    }

    private var manualURLView: some View {
        VStack(spacing: 16) {
            Text("Ссылка на изображение обложки")
                .font(.headline)

            TextField("https://example.com/poster.jpg", text: $manualURLInput)
                .textFieldStyle(.roundedBorder)
                .frame(width: 340)

            HStack {
                Button("Отмена") {
                    showingManualURLSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Применить") {
                    posterURL = manualURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    showingManualURLSheet = false
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .padding(20)
        .frame(width: 380)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url = url {
                        DispatchQueue.main.async {
                            self.posterURL = url.absoluteString
                        }
                    }
                }
                return true
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    if let text = text, text.hasPrefix("http") {
                        DispatchQueue.main.async {
                            self.posterURL = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                }
                return true
            }
        }
        return false
    }
}
