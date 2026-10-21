import SwiftUI
import WidgetKit

struct Snapshot: Codable {
    struct Budget: Codable {
        let title: String
        let percent: Int
        let level: String
        let colorHex: UInt32
    }
    let monthTotal: Decimal
    let currency: String
    let monthName: String
    let budgets: [Budget]
    let updatedAt: Date
    var hidden: Bool? = nil

    static let placeholder = Snapshot(monthTotal: 1284.6, currency: "€", monthName: "жовтні",
                                      budgets: [Budget(title: "Продукти", percent: 72, level: "ok", colorHex: 0x2F9E44),
                                                Budget(title: "Кафе", percent: 91, level: "warning", colorHex: 0xE8590C),
                                                Budget(title: "Одяг", percent: 104, level: "over", colorHex: 0x7048E8)],
                                      updatedAt: .now)

    static func load() -> Snapshot? {
        guard let data = UserDefaults(suiteName: "group.com.kresvel.finance")?.data(forKey: "widgetSnapshot") else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: context.isPreview ? .placeholder : Snapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let entry = Entry(date: .now, snapshot: Snapshot.load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
    }
}

struct KresvelWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View {
        if let snapshot = entry.snapshot {
            switch family {
            case .accessoryCircular:    circular(snapshot)
            case .accessoryRectangular: rectangular(snapshot)
            case .systemMedium:         medium(snapshot)
            default:                    small(snapshot)
            }
        } else {
            Text("Відкрий Kresvel, щоб тут з'явились витрати")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func total(_ s: Snapshot, size: CGFloat) -> some View {
        Text((s.hidden == true ? "••• \(s.currency)" : Self.money(s.monthTotal, s.currency)))
            .font(.system(size: size, weight: .bold, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.5)
            .lineLimit(1)
    }

    private func small(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("У \(s.monthName)").font(.caption).foregroundStyle(.secondary)
            total(s, size: 28)
            Spacer()
            if let top = s.budgets.first {
                HStack(spacing: 6) {
                    Ring(budget: top, lineWidth: 4).frame(width: 18, height: 18)
                    Text("\(top.title) \(top.percent)%").font(.caption2).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func medium(_ s: Snapshot) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Витрачено в \(s.monthName)").font(.caption).foregroundStyle(.secondary)
                total(s, size: 30)
                Spacer()
                Text("оновлено \(s.updatedAt, style: .relative) тому").font(.caption2).foregroundStyle(.tertiary)
            }
            if !s.budgets.isEmpty {
                HStack(spacing: 10) {
                    ForEach(s.budgets.indices, id: \.self) { i in
                        let budget = s.budgets[i]
                        VStack(spacing: 4) {
                            Ring(budget: budget, lineWidth: 5)
                                .overlay(Text("\(budget.percent)%").font(.system(size: 10, weight: .semibold)).monospacedDigit())
                                .frame(width: 44, height: 44)
                            Text(budget.title).font(.system(size: 10)).lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private func circular(_ s: Snapshot) -> some View {
        Group {
            if let top = s.budgets.first {
                Gauge(value: min(Double(top.percent), 100), in: 0...100) {
                    Text(String(top.title.prefix(3)))
                } currentValueLabel: {
                    Text("\(top.percent)")
                }
                .gaugeStyle(.accessoryCircularCapacity)
            } else {
                Text((s.hidden == true ? "••• \(s.currency)" : Self.money(s.monthTotal, s.currency))).font(.caption2).minimumScaleFactor(0.5)
            }
        }
    }

    private func rectangular(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Kresvel · \(s.monthName)").font(.caption2).foregroundStyle(.secondary)
            total(s, size: 20)
            if let top = s.budgets.first {
                Text("\(top.title): \(top.percent)% бюджету").font(.caption2).lineLimit(1)
            }
        }
    }

    static func money(_ value: Decimal, _ symbol: String) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "uk_UA")
        f.numberStyle = .decimal
        f.maximumFractionDigits = value >= 1000 ? 0 : 2
        f.minimumFractionDigits = f.maximumFractionDigits
        return "\(f.string(from: value as NSDecimalNumber) ?? "\(value)") \(symbol)"
    }
}

struct Ring: View {
    let budget: Snapshot.Budget
    var lineWidth: CGFloat = 5

    private var color: Color {
        switch budget.level {
        case "over":    .red
        case "warning": .orange
        default:
            Color(red: Double((budget.colorHex >> 16) & 0xFF) / 255,
                  green: Double((budget.colorHex >> 8) & 0xFF) / 255,
                  blue: Double(budget.colorHex & 0xFF) / 255)
        }
    }

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(Double(budget.percent) / 100, 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct KresvelWidget: Widget {
    let kind = "KresvelWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            KresvelWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Витрати місяця")
        .description("Сума з 1-го числа і бюджети, що найближче до ліміту.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

#Preview(as: .systemMedium) {
    KresvelWidget()
} timeline: {
    Entry(date: .now, snapshot: .placeholder)
}
