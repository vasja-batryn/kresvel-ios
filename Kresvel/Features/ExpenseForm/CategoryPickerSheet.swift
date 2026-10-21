import SwiftUI

struct CategoryPickerSheet: View {
    @Binding var selection: ExpenseCategory
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Категорія")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 34, height: 34)
                        .background(Theme.card2, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Закрити")
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(ExpenseCategory.ordered) { category in
                    let isSelected = category == selection
                    Button {
                        selection = category
                        dismiss()
                    } label: {
                        VStack(spacing: 6) {
                            CategoryIcon(category: category, size: 48)
                            Text(category.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isSelected ? category.color.opacity(0.10) : .clear,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isSelected ? category.color : .clear, lineWidth: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

#Preview {
    @Previewable @State var category: ExpenseCategory = .groceries
    Color.gray.sheet(isPresented: .constant(true)) {
        CategoryPickerSheet(selection: $category)
            .presentationDetents([.height(360)])
    }
}
