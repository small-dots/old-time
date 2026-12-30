import SwiftUI

enum Palette {
    static let paper = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let ink = Color(uiColor: .label)
    static let indigo = UIColor(red: 0.30, green: 0.26, blue: 0.84, alpha: 1)
    static let violet = Color(red: 0.46, green: 0.32, blue: 0.90)
    static let lavender = Color(red: 0.81, green: 0.80, blue: 1)
    static let accent = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return traits.accessibilityContrast == .high
                ? UIColor(red: 0.85, green: 0.84, blue: 1, alpha: 1)
                : UIColor(red: 0.69, green: 0.67, blue: 1, alpha: 1)
        }
        return traits.accessibilityContrast == .high
            ? UIColor(red: 0.19, green: 0.14, blue: 0.68, alpha: 1)
            : indigo
    })
    static let action = LinearGradient(colors: [violet, Color(uiColor: indigo)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension View {
    func journalBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.paper.ignoresSafeArea())
            .toolbarBackground(Palette.paper, for: .navigationBar)
    }
}
