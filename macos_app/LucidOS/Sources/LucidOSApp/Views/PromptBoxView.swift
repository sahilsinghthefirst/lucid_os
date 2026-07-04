// The natural-language prompt box.

import SwiftUI

struct PromptBoxView: View {
    @EnvironmentObject private var state: OverlayState
    @Environment(\.backendClient) private var backend
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundStyle(LucidTheme.accent)

            TextField(
                "Describe your workspace… (\"coding layout, docs on the right\")",
                text: $state.promptText
            )
            .textFieldStyle(.plain)
            .font(LucidTheme.promptFont)
            .foregroundStyle(LucidTheme.textPrimary)
            .focused($focused)
            .onSubmit {
                Task { await state.submitPrompt(to: backend) }
            }

            if !state.promptText.isEmpty {
                Button {
                    Task { await state.submitPrompt(to: backend) }
                } label: {
                    Image(systemName: "return")
                        .foregroundStyle(LucidTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.06))
        )
        .onAppear { focused = true }
    }
}
