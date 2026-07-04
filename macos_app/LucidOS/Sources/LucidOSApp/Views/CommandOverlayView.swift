// Command mode: prompt box + suggested actions + confirm/cancel area.

import SwiftUI

struct CommandOverlayView: View {
    @EnvironmentObject private var state: OverlayState
    @Environment(\.backendClient) private var backend

    var body: some View {
        VStack(spacing: 10) {
            PromptBoxView()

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
