// Usage estimate panel for the dashboard.

import SwiftUI

struct UsageStatusView: View {
    let usage: UsageStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Usage (session)")
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)

            Text(usage.summary)
                .font(LucidTheme.bodyFont)
                .foregroundStyle(LucidTheme.textPrimary)

            Text("prompt \(usage.promptTokens) · completion \(usage.completionTokens)")
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)

            if let error = usage.lastError {
                Text(error)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.danger)
                    .lineLimit(2)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
        )
    }
}
