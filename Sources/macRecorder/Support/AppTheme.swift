import SwiftUI

enum AppTheme {
    static let background = Color(red: 0.055, green: 0.06, blue: 0.07)
    static let panel = Color.white.opacity(0.065)
    static let panelStrong = Color.white.opacity(0.11)
    static let border = Color.white.opacity(0.12)
    static let accent = Color(red: 0.1, green: 0.86, blue: 0.76)
    static let accentMuted = Color(red: 0.1, green: 0.58, blue: 0.53)
    static let recording = Color(red: 0.95, green: 0.22, blue: 0.25)
    static let warning = Color(red: 1.0, green: 0.66, blue: 0.23)
}

extension View {
    func recorderPanel(cornerRadius: CGFloat = 14) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(AppTheme.panel)
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                }
        )
    }
}
