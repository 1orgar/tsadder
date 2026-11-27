import SwiftUI
import AppKit
import UniformTypeIdentifiers

public struct PosterView: View {
    @Binding var posterURL: String
    let torrentTitle: String
    var isAutoSearching: Bool = false
    var onSearchRequested: () -> Void

    @State private var isHovering: Bool = false
    @State private var isTargetedForDrop: Bool = false
    @State private var showingManualURLSheet: Bool = false
    @State private var manualURLInput: String = ""

    public init(
        posterURL: Binding<String>,
        torrentTitle: String,
        isAutoSearching: Bool = false,
        onSearchRequested: @escaping () -> Void
    ) {
        self._posterURL = posterURL
        self.torrentTitle = torrentTitle
        self.isAutoSearching = isAutoSearching
        self.onSearchRequested = onSearchRequested
    }

    public var body: some View {
        ZStack {
            let trimmed = posterURL.trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmed.lowercased().hasPrefix("data:image"),
               let nsImg = ImageDataHelper.decodeDataURI(trimmed) {
                Image(nsImage: nsImg)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if !trimmed.isEmpty, let url = URL(string: trimmed) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        loadingView(label: "Загрузка...")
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
            } else if isAutoSearching {
                loadingView(label: "Поиск...")
            } else {
                fallbackPlaceholder()
            }

            // Hover Controls Overlay
            if isHovering || isTargetedForDrop {
                ZStack {
                    Color.black.opacity(0.68)

                    VStack(spacing: 6) {
                        Button(action: onSearchRequested) {
                            Label("Найти", systemImage: "magnifyingglass")
                                .font(.system(size: 11, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.2))
                                .foregroundColor(.white)
                                .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        Button(action: pasteFromClipboard) {
                            Label("Вставить", systemImage: "doc.on.clipboard")
                                .font(.system(size: 11, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.2))
                                .foregroundColor(.white)
                                .cornerRadius(6)
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 10) {
                            Button(action: {
                                manualURLInput = posterURL.hasPrefix("data:") ? "" : posterURL
                                showingManualURLSheet = true
                            }) {
                                Image(systemName: "link")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white.opacity(0.9))
                            }
                            .buttonStyle(.plain)
                            .help("Указать прямую ссылку")

                            if !posterURL.isEmpty {
                                Button(action: {
                                    posterURL = ""
                                }) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundColor(.red.opacity(0.95))
                                }
                                .buttonStyle(.plain)
                                .help("Удалить обложку")
                            }
                        }
                        .padding(.top, 2)
                    }
                    .padding(.horizontal, 8)
                }
                .transition(.opacity)
            }
        }
        .frame(width: 104, height: 152)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    isTargetedForDrop ? Color.accentColor : Color.secondary.opacity(0.25),
                    lineWidth: isTargetedForDrop ? 2 : 1
                )
        )
        .shadow(color: Color.black.opacity(0.12), radius: 4, x: 0, y: 2)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onDrop(of: [.fileURL, .image, .url, .utf8PlainText], isTargeted: $isTargetedForDrop) { providers in
            handleDrop(providers: providers)
        }
        .sheet(isPresented: $showingManualURLSheet) {
            manualURLView
        }
    }

    private func loadingView(label: String) -> some View {
        ZStack {
            Color.secondary.opacity(0.12)
            VStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(label)
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
            }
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

                Text("Нажмите или перетащите")
                    .font(.system(size: 8))
                    .foregroundColor(.secondary.opacity(0.75))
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
                .onSubmit {
                    applyManualURL()
                }

            HStack {
                Button("Отмена") {
                    showingManualURLSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Применить") {
                    applyManualURL()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 380)
    }

    private func applyManualURL() {
        posterURL = manualURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        showingManualURLSheet = false
    }

    private func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let images = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let firstImg = images.first,
           let dataURI = ImageDataHelper.makePosterDataURI(from: firstImg) {
            posterURL = dataURI
            return
        }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           (str.hasPrefix("http://") || str.hasPrefix("https://") || str.hasPrefix("data:image")) {
            posterURL = str
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let fileURL: URL? = {
                        if let data = item as? Data {
                            return URL(dataRepresentation: data, relativeTo: nil)
                        }
                        return item as? URL
                    }()
                    if let fileURL = fileURL {
                        if fileURL.isFileURL {
                            if let dataURI = ImageDataHelper.makePosterDataURI(fromFileURL: fileURL) {
                                DispatchQueue.main.async {
                                    self.posterURL = dataURI
                                }
                            }
                        } else {
                            DispatchQueue.main.async {
                                self.posterURL = fileURL.absoluteString
                            }
                        }
                    }
                }
                return true
            } else if provider.canLoadObject(ofClass: NSImage.self) {
                _ = provider.loadObject(ofClass: NSImage.self) { object, _ in
                    if let img = object as? NSImage,
                       let dataURI = ImageDataHelper.makePosterDataURI(from: img) {
                        DispatchQueue.main.async {
                            self.posterURL = dataURI
                        }
                    }
                }
                return true
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url = url {
                        if url.isFileURL {
                            if let dataURI = ImageDataHelper.makePosterDataURI(fromFileURL: url) {
                                DispatchQueue.main.async { self.posterURL = dataURI }
                            }
                        } else {
                            DispatchQueue.main.async { self.posterURL = url.absoluteString }
                        }
                    }
                }
                return true
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    if let text = text?.trimmingCharacters(in: .whitespacesAndNewlines),
                       (text.hasPrefix("http://") || text.hasPrefix("https://") || text.hasPrefix("data:image")) {
                        DispatchQueue.main.async {
                            self.posterURL = text
                        }
                    }
                }
                return true
            }
        }
        return false
    }
}
