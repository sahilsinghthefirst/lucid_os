// LucidOS visual language: compact, glassy/dark, readable at a distance on
// an XREAL ultrawide (docs/MACOS_OVERLAY_PLAN.md).
//
// Design constraints that shaped these values:
// - The XREAL virtual screen sits ~1m+ away: minimum ~12pt effective text,
//   generous contrast, no thin grays on transparency.
// - The overlay floats over real work: dark translucent panels
//   (ultraThinMaterial-style) rather than opaque cards.
// - Chrome must stay compact so the work area stays clear.

import SwiftUI

enum LucidTheme {
    // Palette
    static let panelBackground = Color.black.opacity(0.55)
    static let panelStroke = Color.white.opacity(0.12)
    static let textPrimary = Color.white.opacity(0.92)
    static let textSecondary = Color.white.opacity(0.60)
    static let accent = Color(red: 0.45, green: 0.75, blue: 1.0)   // lucid blue
    static let ok = Color(red: 0.45, green: 0.85, blue: 0.55)
    static let warn = Color(red: 1.0, green: 0.75, blue: 0.35)
    static let danger = Color(red: 1.0, green: 0.45, blue: 0.45)
    static let stub = Color.white.opacity(0.35)                    // dummy panels

    // Metrics
    static let cornerRadius: CGFloat = 12
    static let panelPadding: CGFloat = 12
    static let passiveBarHeight: CGFloat = 28

    // Type
    static let statusFont = Font.system(size: 12, weight: .medium, design: .rounded)
    static let bodyFont = Font.system(size: 13, weight: .regular)
    static let promptFont = Font.system(size: 15, weight: .regular)
    static let titleFont = Font.system(size: 13, weight: .semibold, design: .rounded)
}

/// Shared glassy panel chrome for every overlay surface.
struct LucidPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(LucidTheme.panelPadding)
            .background(
                RoundedRectangle(cornerRadius: LucidTheme.cornerRadius)
                    .fill(LucidTheme.panelBackground)
                    .background(.ultraThinMaterial,
                                in: RoundedRectangle(cornerRadius: LucidTheme.cornerRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: LucidTheme.cornerRadius)
                            .stroke(LucidTheme.panelStroke, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func lucidPanel() -> some View { modifier(LucidPanel()) }
}
