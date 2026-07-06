// Confirm/cancel card for confirmation-required tools.
//
// Safety-critical UI (docs/SAFETY_MODEL.md): must show the tool name, the
// exact arguments, and the declared side effects verbatim. Nothing executes
// until the user explicitly clicks Confirm; Cancel and Esc both refuse.

import SwiftUI

struct ConfirmActionView: View {
    @EnvironmentObject private var state: OverlayState
    @Environment(\.backendClient) private var backend

    var body: some View {
        if let action = state.pendingConfirmation {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundStyle(LucidTheme.warn)
                    Text("Confirm action")
                        .font(LucidTheme.titleFont)
                        .foregroundStyle(LucidTheme.textPrimary)
                }

                Group {
                    row(label: "Tool", value: action.toolName)
                    row(label: "Arguments", value: action.argumentsDescription)
                    row(label: "Side effects",
                        value: action.sideEffects.joined(separator: "; "))
                    row(label: "Pending id", value: action.id)
                }

                // Notes preview (when the pending action is a note write).
                if let preview = state.notePreview {
                    Divider().overlay(LucidTheme.panelStroke)
                    Group {
                        row(label: "Note", value: preview.note)
                        row(label: "Path", value: preview.relativePath)
                        row(label: "Summary", value: preview.summary)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await state.confirmPending(backend: backend) }
                    } label: {
                        Text("Confirm")
                            .font(LucidTheme.bodyFont)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(LucidTheme.warn.opacity(0.25),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(LucidTheme.warn)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.return, modifiers: [.command])

                    Button {
                        Task { await state.cancelPending(backend: backend) }
                    } label: {
                        Text("Cancel")
                            .font(LucidTheme.bodyFont)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Color.white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(LucidTheme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.escape, modifiers: [])

                    Spacer()
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(LucidTheme.warn.opacity(0.5), lineWidth: 1)
                    .background(LucidTheme.warn.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 10))
            )
        }
    }

    private func row(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(label)
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)
                .frame(width: 84, alignment: .leading)
            Text(value)
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textPrimary)
                .textSelection(.enabled)
        }
    }
}
