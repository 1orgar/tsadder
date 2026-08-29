import SwiftUI

public struct CategoryChipPicker: View {
    let categories: [String]
    @Binding var selectedCategory: String
    var onAddCategory: (String) -> Void

    @State private var isAddingNew: Bool = false
    @State private var newCategoryName: String = ""

    public init(
        categories: [String],
        selectedCategory: Binding<String>,
        onAddCategory: @escaping (String) -> Void
    ) {
        self.categories = categories
        self._selectedCategory = selectedCategory
        self.onAddCategory = onAddCategory
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Категория")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)

            // Category Chips in wrapping or scrollable layout
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.self) { category in
                        CategoryChip(
                            title: category,
                            isSelected: selectedCategory == category,
                            action: {
                                selectedCategory = category
                            }
                        )
                    }

                    // Plus button / Add new category inline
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
                            Label("Добавить", systemImage: "plus")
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
}

struct CategoryChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected
                        ? Color.accentColor
                        : Color.secondary.opacity(0.12)
                )
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
