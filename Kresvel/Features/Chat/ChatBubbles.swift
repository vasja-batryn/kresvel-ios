import SwiftUI

struct UserBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 60)
            Text(text)
                .font(.system(size: 16))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.accent, in: UnevenRoundedRectangle(
                    topLeadingRadius: 20, bottomLeadingRadius: 20,
                    bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
        }
    }
}

struct AgentBubble<Content: View>: View {
    var fillsWidth = false
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            AgentAvatar(size: 26)
            content
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, fillsWidth ? 0 : 14)
                .padding(.vertical, fillsWidth ? 0 : 10)
                .frame(maxWidth: fillsWidth ? .infinity : nil, alignment: .leading)
                .background(Theme.card, in: UnevenRoundedRectangle(
                    topLeadingRadius: 20, bottomLeadingRadius: 6,
                    bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous))
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: 20, bottomLeadingRadius: 6,
                    bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous))
                .shadow(color: Theme.shadow, radius: 12, y: 6)
            if !fillsWidth { Spacer(minLength: 40) }
        }
    }
}

struct ThinkingBubble: View {
    let since: Date
    var onStop: () -> Void = {}

    private let longAfter = 8

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(since)))
            AgentBubble {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        BouncingDots()
                        Text("Думаю… \(seconds) с")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.ink2)
                            .monospacedDigit()
                    }
                    if seconds >= longAfter {
                        Text("Агент робить кілька кроків: шукає записи, рахує суми. Ще кілька секунд.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Зупинити", action: onStop)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(Theme.card2, in: Capsule())
                            .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
                .animation(.snappy, value: seconds >= longAfter)
            }
        }
    }
}

struct BouncingDots: View {
    @State private var animate = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Theme.accentText)
                    .frame(width: 7, height: 7)
                    .opacity(animate ? 1 : 0.25)
                    .offset(y: animate ? -3 : 0)
                    .animation(.easeInOut(duration: 0.6)
                                .repeatForever()
                                .delay(Double(index) * 0.16), value: animate)
            }
        }
        .onAppear { animate = true }
    }
}

struct ReportBubble: View {
    let report: ReportAnswer

    private var maxValue: Double { max(report.bars.map(\.value).max() ?? 1, 0.01) }

    var body: some View {
        AgentBubble(fillsWidth: true) {
            VStack(alignment: .leading, spacing: 0) {
                Text(LocalizedStringKey(report.markdown))
                    .font(.system(size: 16))
                    .padding(EdgeInsets(top: 12, leading: 14, bottom: 4, trailing: 14))

                bars
                    .padding(.horizontal, 16)
                    .padding(.top, 22)

                Rectangle().fill(Theme.line).frame(height: 1)

                ForEach(Array(report.stores.enumerated()), id: \.offset) { index, store in
                    if index > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                    HStack(spacing: 10) {
                        Text("\(index + 1)").foregroundStyle(Theme.ink2).frame(width: 20, alignment: .leading)
                        Text(store.name).fontWeight(.medium)
                        Spacer()
                        Text(store.count).foregroundStyle(Theme.ink2)
                        Text(Money.format(store.total, report.currency))
                            .fontWeight(.semibold)
                            .frame(width: 80, alignment: .trailing)
                    }
                    .font(.system(size: 14))
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                }
            }
        }
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 12) {
            ForEach(Array(report.bars.enumerated()), id: \.offset) { index, bar in
                let isHighlighted = index == report.highlightedBar
                VStack(spacing: 6) {
                    Text(Money.format(bar.value, report.currency)
                            .replacingOccurrences(of: " " + (Money.symbols[report.currency] ?? report.currency), with: ""))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                        .monospacedDigit()
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill((report.category?.color ?? Theme.accent).opacity(isHighlighted ? 1 : 0.3))
                        .frame(height: max(4, 84 * bar.value / maxValue))
                    Text(bar.label)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.ink2)
                        .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct ChoiceChips: View {
    let options: [String]
    let selected: String?
    var onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                let isOn = option == selected
                Button { onSelect(option) } label: {
                    Text(option)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isOn ? .white : Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(isOn ? Theme.accent : Theme.card, in: Capsule())
                        .overlay(Capsule().stroke(isOn ? Theme.accent : Theme.line2))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.leading, 34)
    }
}
