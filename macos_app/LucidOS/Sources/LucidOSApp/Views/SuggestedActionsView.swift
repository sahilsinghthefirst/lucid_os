// Suggested actions returned by the backend for the current prompt.
// Confirmation-required actions are visually flagged before selection.

import SwiftUI

struct SuggestedActionsView: View {
    @EnvironmentObject private var state: OverlayState
    @Environment(\.backendClient) private var backend

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Suggested actions")
                .font(LucidTheme.titleFont)
                .foregroundStyle(LucidTheme.textSecondary)

            ForEach(state.suggestedActions) { action in
                Button {
                    Task { await state.select(action: action, backend: backend) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: action.requiresConfirmation
                              ? "exclamationmark.shield"
                              : "checkmark.circle")
                            .foregroundStyle(action.requiresConfirmation
                                             ? LucidTheme.warn
                                             : LucidTheme.ok)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.summary)
                                .font(LucidTheme.bodyFont)
                                .foregroundStyle(LucidTheme.textPrimary)
                            Text("\(action.toolName) · \(action.argumentsDescription)")
                                .font(LucidTheme.statusFont)
                                .foregroundStyle(LucidTheme.textSecondary)
                        }
                        Spacer()
                        if action.requiresConfirmation {
                            Text("confirm required")
                                .font(LucidTheme.statusFont)
                                .foregroundStyle(LucidTheme.warn)
                        }
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.05))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
