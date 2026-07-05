// Command mode: prompt box + suggested actions + confirm/cancel area.

import SwiftUI

struct CommandOverlayView: View {
    @EnvironmentObject private var state: OverlayState
    @Environment(\.backendClient) private var backend

    var body: some View {
        VStack(spacing: 10) {
            PromptBoxView()

            if !state.lastBackendMessage.isEmpty {
                Text(state.lastBackendMessage)
                    .font(LucidTheme.bodyFont)
                    .foregroundStyle(LucidTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }

            if let result = state.lastActionResult,
               state.pendingConfirmation == nil {
                Text(result.detail)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(result.succeeded
                                     ? LucidTheme.ok : LucidTheme.warn)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }

            if !state.suggestedActions.isEmpty {
                SuggestedActionsView()
            }

            if state.pendingConfirmation != nil {
                ConfirmActionView()
            }

            HStack {
                Text("Esc to dismiss · Option+Space to reopen")
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.textSecondary)
                Spacer()
                Button("Dashboard") { state.mode = .expandedDashboard }
                    .buttonStyle(.plain)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.accent)
            }
            .padding(.horizontal, 4)
        }
        .lucidPanel()
    }
}
