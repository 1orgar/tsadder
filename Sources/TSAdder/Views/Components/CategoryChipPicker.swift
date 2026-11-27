import SwiftUI

public struct CategoryChipPicker: View {
    let categories: [String]
    @Binding var selectedCategory: String
    var isAutoDetected: Bool = false
    var onAddCategory: (String) -> Void

    @State private var isAddingNew: Bool = false
    @State private var newCategoryName: String = ""

    public init(
        categories: [String],
        selectedCategory: Binding<String>,
        isAutoDetected: Bool = false,
        onAddCategory: @escaping (String) -> Void
    ) {
        self.categories = categories
        self._selectedCategory = selectedCategory
        self.isAutoDetected = isAutoDetected
        self.onAddCategory = onAddCategory
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Категория")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)

                if isAutoDetected {
                    Text("авто")
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.14))
                        .foregroundColor(.accentColor)
                        .cornerRadius(4)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(categories, id: \.self) { category in
                        CategoryChip(
                            title: category,
                            icon: Self.icon(for: category),
                            isSelected: selectedCategory == category,
                            action: {
                                selectedCategory = category
                            }
                        )
                    }

                    if isAddingNew {
                        HStack(spacing: 4) {
                            TextField("Название", text: $newCategoryName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                                .onSubmit {
                                    submitNewCategory()
                                }

                            Button(action: submitNewCategory) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            }
                            .buttonStyle(.plain)
                            .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button(action: {
                                isAddingNew = false
                                newCategoryName = ""
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.leading, 4)
                    } else {
                        Button(action: {
                            isAddingNew = true
                        }) {
                            Label("Своя", systemImage: "plus")
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.12))
                                .foregroundColor(.primary)
                                .cornerRadius(14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func submitNewCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            onAddCategory(trimmed)
            selectedCategory = trimmed
            newCategoryName = ""
            isAddingNew = false
        }
    }

    private static func icon(for category: String) -> String? {
        switch category.lowercased() {
        case "фильмы", "movie", "movies": return "film"
        case "сериалы", "tv", "series": return "tv"
        case "мультфильмы": return "sparkles.tv"
        case "аниме", "anime": return "sparkles"
        case "передачи": return "play.tv"
        case "музыка", "music": return "music.note"
        case "игры": return "gamecontroller"
        case "книги": return "book"
        case "другое", "other": return "folder"
        default: return nil
        }
    }
}

struct CategoryChip: View {
    let title: String
    let icon: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 10))
                }
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                isSelected
                    ? Color.accentColor
                    : Color.secondary.opacity(0.12)
            )
            .foregroundColor(isSelected ? .white : .primary)
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }
}
