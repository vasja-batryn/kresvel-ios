import SwiftUI

enum AppTab: CaseIterable {
    case home, expenses, reports, plan

    var symbol: String {
        switch self {
        case .home:     "house"
        case .expenses: "list.bullet.rectangle.portrait"
        case .reports:  "chart.pie"
        case .plan:     "square.grid.2x2"
        }
    }

    var title: String {
        switch self {
        case .home:     "Головна"
        case .expenses: "Витрати"
        case .reports:  "Звіти"
        case .plan:     "Планування"
        }
    }
}

struct AgentTabBar: View {
    @Binding var selection: AppTab
    var onAgentTap: () -> Void
    var onScan: () -> Void = {}
    var onManual: () -> Void = {}

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.home)
            tabButton(.expenses)
            AgentButton(action: onAgentTap)
                .contentShape(.contextMenuPreview, Circle())
                .contextMenu {
                    Button(action: onAgentTap) { Label("Написати агенту", systemImage: "bubble.left.fill") }
                    Button(action: onScan) { Label("Фото чека", systemImage: "doc.viewfinder") }
                    Button(action: onManual) { Label("Витрата вручну", systemImage: "square.and.pencil") }
                }
                .frame(width: 80)
            tabButton(.reports)
            tabButton(.plan)
        }
        .frame(height: 64)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Theme.tab, in: Capsule())
        .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
        .shadow(color: Color(hex: 0x0A143C, opacity: 0.25), radius: 15, y: 10)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let isActive = selection == tab
        return Button {
            selection = tab
        } label: {
            Image(systemName: tab.symbol)
                .symbolVariant(isActive ? .fill : .none)
                .font(.system(size: 22))
                .foregroundStyle(isActive ? Theme.accentText : Theme.ink2)
                .frame(width: 48, height: 44)
                .background(isActive ? Theme.accentSoft : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(tab.title)
    }
}

struct AgentButton: View {
    var action: () -> Void
    @State private var glow = false

    var body: some View {
        Button(action: action) {
            Image("AgentIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 62 * 1.38, height: 62 * 1.38)
                .frame(width: 62, height: 62)
                .clipShape(Circle())
                .background(Color(hex: 0x050814), in: Circle())
                .overlay(Circle().stroke(Theme.bg, lineWidth: 3))
                .shadow(color: glow ? Color(hex: 0x786EFF, opacity: 0.7) : Color(hex: 0x2F5BFF, opacity: 0.55),
                        radius: glow ? 15 : 11, y: 8)
        }
        .buttonStyle(.plain)
        .offset(y: -12)
        .accessibilityLabel("Чат з агентом")
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
    }
}

#Preview {
    @Previewable @State var tab = AppTab.home
    ZStack(alignment: .bottom) {
        Theme.bg.ignoresSafeArea()
        AgentTabBar(selection: $tab, onAgentTap: {})
            .padding(.horizontal, 14)
    }
}
