import SwiftUI

struct ReceiptFlowView: View {
    @State private var model: ReceiptFlowModel
    var onSaved: (Int) -> Void = { _ in }
    var onRetake: () -> Void = {}
    var onManual: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var isPhotoOpen = false

    init(input: ReceiptInput, api: APIClient?, onSaved: @escaping (Int) -> Void = { _ in },
         onRetake: @escaping () -> Void = {}, onManual: @escaping () -> Void = {}) {
        _model = State(initialValue: ReceiptFlowModel(input: input, api: api))
        self.onSaved = onSaved
        self.onRetake = onRetake
        self.onManual = onManual
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.phase {
                case .reading:
                    ReadingView(model: model, onCancel: { dismiss() })
                case .review:
                    review
                case .unreadable(let message):
                    FailureView(message: message, showsTips: true, primaryTitle: "Зняти ще раз",
                                primary: { onRetake(); dismiss() },
                                secondary: { onManual(); dismiss() })
                case .failed(let message):
                    FailureView(message: message, showsTips: false, primaryTitle: "Спробувати ще раз",
                                primary: { Task { await model.start() } },
                                secondary: { onManual(); dismiss() })
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .toolbar {
                if model.phase != .reading {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Закрити")
                    }
                }
                if model.phase == .review {
                    ToolbarItem(placement: .principal) {
                        Text(model.title).font(.system(size: 17, weight: .semibold))
                    }
                    if model.input.preview != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { isPhotoOpen = true } label: { Image(systemName: "photo") }
                                .accessibilityLabel("Показати чек")
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .animation(.snappy, value: model.phase)
        }
        .task { await model.start() }
        .sheet(isPresented: $isPhotoOpen) {
            if let image = model.input.preview {
                ScrollView {
                    Image(uiImage: image).resizable().scaledToFit().padding()
                }
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text([model.merchant, model.items.first.map { DayText.short($0.spentOn) }]
                                .compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink2)
                        Text(Money.format(model.receiptTotal ?? model.itemsTotal, model.currency))
                            .font(.system(size: 30, weight: .bold))
                            .tracking(-0.9)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                    }
                    Spacer()
                    Text("у чеку")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                        .padding(.bottom, 6)
                }
                .padding(.horizontal, 4)

                if let diff = model.mismatch {
                    MismatchBanner(diff: diff, itemsTotal: model.itemsTotal,
                                   receiptTotal: model.receiptTotal ?? 0, currency: model.currency,
                                   onAddLine: { withAnimation(.snappy) { model.addMismatchLine() } })
                }

                VStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { FormDivider() }
                        ReceiptItemRow(item: item) { model.toggle(item) }
                    }
                }
                .card(radius: 20)

                if let error = model.saveError {
                    Text(error)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.redText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.redSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .safeAreaInset(edge: .bottom) { saveBar }
    }

    private var saveBar: some View {
        let count = model.selected.count
        return VStack(spacing: 8) {
            HStack {
                Text("Вибрано \(count) з \(model.items.count)")
                    .foregroundStyle(Theme.ink2)
                Spacer()
                Text(Money.format(model.selectedTotal, model.currency))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
            }
            .font(.system(size: 14))
            .padding(.horizontal, 4)

            Button {
                Task {
                    if await model.save() {
                        onSaved(count)
                        dismiss()
                    }
                }
            } label: {
                ZStack {
                    if model.isSaving {
                        ProgressView().tint(.white)
                    } else {
                        Text(count == 0 ? "Вибери хоча б одну позицію" : "Зберегти \(count) \(Plural.positions(count))")
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(count == 0 ? Theme.ink3 : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(count == 0 ? Theme.card2 : Theme.accent,
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(count == 0 || model.isSaving)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.bg)
    }
}

private struct ReadingView: View {
    let model: ReceiptFlowModel
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            receiptPreview
            Spacer(minLength: 0)
            statusCard
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var receiptPreview: some View {
        Group {
            if let image = model.input.preview {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "doc.text").font(.system(size: 60)).foregroundStyle(Theme.ink3)
                    .frame(width: 220, height: 320)
                    .background(Theme.card)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { ScanLine() }
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
        .shadow(color: Color(red: 0.04, green: 0.08, blue: 0.24).opacity(0.3), radius: 25, y: 18)
        .padding(.horizontal, 40)
        .frame(maxHeight: 420)
    }

    private var statusCard: some View {
        TimelineView(.periodic(from: model.startedAt, by: 1)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(model.startedAt)))
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    AgentAvatar(size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Читаю чек…")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("\(elapsed) с · зазвичай до 15 с")
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink2)
                    }
                    Spacer()
                    BouncingDots()
                }
                ProgressView(value: min(Double(elapsed) / 15, 0.9))
                    .tint(Theme.accent)
                    .animation(.linear(duration: 1), value: elapsed)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                        Text("Надіслано \(model.input.sizeText)").foregroundStyle(Theme.ink)
                    }
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(elapsed < 20 ? "Розбираю позиції…" : "Довгий чек, ще трохи…")
                    }
                    .foregroundStyle(Theme.ink2)
                }
                .font(.system(size: 15))

                Button(action: onCancel) {
                    Text("Скасувати")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .card(radius: 26)
        }
    }
}

private struct ScanLine: View {
    @State private var atBottom = false

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [Theme.accent.opacity(0), Theme.accent.opacity(0.35), Theme.accent],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 44)
                .offset(y: atBottom ? proxy.size.height - 44 : 0)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { atBottom = true }
        }
    }
}

private struct MismatchBanner: View {
    let diff: Decimal
    let itemsTotal: Decimal
    let receiptTotal: Decimal
    let currency: String
    var onAddLine: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(Theme.warn)
            VStack(alignment: .leading, spacing: 3) {
                Text("Сума позицій не збігається з чеком")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("Позиції \(Money.format(itemsTotal, currency)) · чек \(Money.format(receiptTotal, currency)) · \(diff > 0 ? "бракує" : "зайве") \(Money.format(abs(diff), currency))")
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
                if diff > 0 {
                    Button("Додати рядок на \(Money.format(diff, currency))", action: onAddLine)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accentText)
                        .padding(.top, 2)
                } else {
                    Text("Можливо, модель не врахувала знижку. Зніми зайве галочкою.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Theme.warnSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.warn.opacity(0.3)))
    }
}

private struct ReceiptItemRow: View {
    let item: ReceiptItem
    var onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(item.isSelected ? Theme.accent : Theme.ink3)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.item)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text("\(item.quantity) шт · \(item.category.title)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 8)
                Text(Money.format(item.amount, item.currency))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .opacity(item.isSelected ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: item.isSelected)
        .accessibilityAddTraits(item.isSelected ? .isSelected : [])
    }
}

private struct FailureView: View {
    let message: String
    let showsTips: Bool
    let primaryTitle: String
    var primary: () -> Void
    var secondary: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: "doc.text.viewfinder")
                        .font(.system(size: 64, weight: .light))
                        .foregroundStyle(Theme.ink3)
                        .frame(width: 150, height: 190)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "exclamationmark")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Theme.red, in: Circle())
                                .overlay(Circle().stroke(Theme.bg, lineWidth: 3))
                                .offset(x: 14, y: 14)
                        }
                        .padding(.bottom, 14)

                    Text(showsTips ? "Не вдалося прочитати чек" : "Не вдалося надіслати чек")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text(message)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink2)
                        .multilineTextAlignment(.center)

                    if showsTips {
                        VStack(alignment: .leading, spacing: 0) {
                            tip("sun.max", "Зніми при денному світлі, без відблисків")
                            FormDivider()
                            tip("viewfinder", "Увесь чек має бути в кадрі")
                            FormDivider()
                            tip("doc.richtext", "Довгий чек? Спробуй PDF від магазину")
                        }
                        .card(radius: 20)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }

            VStack(spacing: 10) {
                Button(action: primary) {
                    Label(primaryTitle, systemImage: showsTips ? "camera.fill" : "arrow.clockwise")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                Button(action: secondary) {
                    Text("Ввести вручну")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .card(radius: 18)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(Theme.accentText)
                .frame(width: 24)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

#Preview("Чек · демо") {
    ReceiptFlowView(input: ReceiptInput(data: Data(count: 84_000), filename: "receipt.jpg",
                                        mimeType: "image/jpeg", preview: nil), api: nil)
}
