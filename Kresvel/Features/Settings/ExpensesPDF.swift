import SwiftUI

enum ExpensesPDF {
    static let page = CGSize(width: 595, height: 842)
    static let rowsPerPage = 34

    static func make(_ expenses: [Expense], title: String, to url: URL) throws {
        var box = CGRect(origin: .zero, size: page)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        let sorted = expenses.sorted { $0.spentOn < $1.spentOn }
        let chunks = stride(from: 0, to: sorted.count, by: rowsPerPage).map { Array(sorted[$0..<min($0 + rowsPerPage, sorted.count)]) }
        let total = chunks.count + 1
        var pages: [AnyView] = [AnyView(SummaryPage(expenses: sorted, title: title, pageCount: total))]
        pages += chunks.enumerated().map { index, rows in
            AnyView(RowsPage(rows: rows, title: title, number: index + 2, pageCount: total))
        }
        for content in pages {
            let renderer = ImageRenderer(content: content
                .frame(width: page.width, height: page.height)
                .background(.white)
                .environment(\.colorScheme, .light))
            renderer.render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
    }
}

private struct CategorySum: Hashable {
    let category: ExpenseCategory
    let sum: Decimal
}

private struct Totals {
    let total: Decimal
    let byCategory: [CategorySum]
    let withoutRate: Int

    init(_ expenses: [Expense]) {
        var sums: [ExpenseCategory: Decimal] = [:]
        var total: Decimal = 0
        var missing = 0
        for e in expenses {
            guard let base = e.amountBase else { missing += 1; continue }
            sums[e.category, default: 0] += base
            total += base
        }
        self.total = total
        self.byCategory = sums.map { CategorySum(category: $0.key, sum: $0.value) }.sorted { $0.sum > $1.sum }
        self.withoutRate = missing
    }
}

private struct PageFrame<Content: View>: View {
    let title: String
    let number: Int
    let pageCount: Int
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Kresvel").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0x2F5BFF))
                Spacer()
                Text(title).font(.system(size: 11)).foregroundStyle(.gray)
            }
            .padding(.bottom, 18)
            content
            Spacer(minLength: 0)
            HStack {
                Text("Створено \(Date.now.formatted(date: .long, time: .omitted))")
                Spacer()
                Text("\(number) / \(pageCount)")
            }
            .font(.system(size: 9))
            .foregroundStyle(.gray)
        }
        .padding(40)
    }
}

private struct SummaryPage: View {
    let expenses: [Expense]
    let title: String
    let pageCount: Int

    var body: some View {
        let totals = Totals(expenses)
        let maxSum = totals.byCategory.first?.sum ?? 1
        PageFrame(title: title, number: 1, pageCount: pageCount) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Витрати · \(title)").font(.system(size: 22, weight: .bold)).foregroundStyle(.black)
                Text(Money.plain(totals.total)).font(.system(size: 36, weight: .semibold)).monospacedDigit().foregroundStyle(.black)
                Text("\(expenses.count) \(Plural.records(expenses.count))"
                     + (totals.withoutRate > 0 ? " · без курсу НБУ: \(totals.withoutRate) (не в сумі)" : ""))
                    .font(.system(size: 12)).foregroundStyle(.gray)
            }
            .padding(.bottom, 28)

            Text("За категоріями").font(.system(size: 14, weight: .semibold)).foregroundStyle(.black).padding(.bottom, 10)
            VStack(spacing: 9) {
                ForEach(totals.byCategory, id: \.category) { row in
                    HStack(spacing: 10) {
                        Text(row.category.title).font(.system(size: 12)).foregroundStyle(.black)
                            .frame(width: 110, alignment: .leading)
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(row.category.color)
                                .frame(width: max(2, geo.size.width * CGFloat(truncating: (row.sum / maxSum) as NSDecimalNumber)))
                        }
                        .frame(height: 10)
                        Text(Money.plain(row.sum)).font(.system(size: 12)).monospacedDigit().foregroundStyle(.black)
                            .frame(width: 90, alignment: .trailing)
                        Text(percent(row.sum, of: totals.total)).font(.system(size: 11)).foregroundStyle(.gray)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func percent(_ part: Decimal, of whole: Decimal) -> String {
        guard whole > 0 else { return "" }
        return "\(Int((NSDecimalNumber(decimal: part / whole * 100)).doubleValue.rounded()))%"
    }
}

private struct RowsPage: View {
    let rows: [Expense]
    let title: String
    let number: Int
    let pageCount: Int

    var body: some View {
        PageFrame(title: title, number: number, pageCount: pageCount) {
            VStack(spacing: 0) {
                row(date: "Дата", item: "Що", category: "Категорія", original: "Сума", base: "В осн. валюті", header: true)
                ForEach(rows) { e in
                    row(date: ReportDates.dayMonth(e.spentOn),
                        item: e.merchant.map { "\(e.item) · \($0)" } ?? e.item,
                        category: e.category.title,
                        original: e.currency == BaseCurrency.code ? "" : Money.plain(e.amount, e.currency),
                        base: e.amountBase.map { Money.plain($0) } ?? "—",
                        header: false)
                }
            }
        }
    }

    private func row(date: String, item: String, category: String, original: String, base: String, header: Bool) -> some View {
        HStack(spacing: 8) {
            Text(date).frame(width: 60, alignment: .leading)
            Text(item).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(category).lineLimit(1).frame(width: 80, alignment: .leading)
            Text(original).monospacedDigit().frame(width: 80, alignment: .trailing)
            Text(base).monospacedDigit().frame(width: 85, alignment: .trailing)
        }
        .font(.system(size: 10, weight: header ? .semibold : .regular))
        .foregroundStyle(header ? .gray : .black)
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0xE9ECEF)).frame(height: 0.5) }
    }
}
