import SwiftUI

struct InsightsCard: View {
    let insights: [InsightDTO]
    var onAsk: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Що помітив агент", systemImage: "sparkles")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("Розпитати", action: onAsk)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }
            ForEach(insights.prefix(3)) { insight in
                InsightRow(insight: insight)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16))
        .card()
    }
}

struct InsightRow: View {
    let insight: InsightDTO

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(insight.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(insight.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var symbol: String {
        if insight.kind == "subscription_soon" { return "repeat" }
        return switch insight.severity {
        case .alert:   "exclamationmark.octagon.fill"
        case .warning: "hourglass"
        case .info:    "arrow.up.right"
        case .good:    "arrow.down.right"
        }
    }

    private var color: Color {
        switch insight.severity {
        case .alert:   Theme.red
        case .warning: Theme.warn
        case .info:    Theme.accent
        case .good:    Theme.green
        }
    }
}
