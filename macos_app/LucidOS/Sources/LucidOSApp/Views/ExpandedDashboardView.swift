// Expanded dashboard: full status view with dummy input panels.

import SwiftUI

struct ExpandedDashboardView: View {
    @EnvironmentObject private var state: OverlayState
    @Environment(\.backendClient) private var backend

    private let columns = [
        GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("LucidOS Dashboard")
                    .font(LucidTheme.titleFont)
                    .foregroundStyle(LucidTheme.accent)
                Spacer()
                Button("Close") { state.dismissToPassive() }
                    .buttonStyle(.plain)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.textSecondary)
                    .keyboardShortcut(.escape, modifiers: [])
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                section("Model") {
                    line(state.modelStatus.providerName, secondary: false)
                    line(state.modelStatus.modelName, secondary: true)
                    line("backend: \(state.backendLabel)", secondary: true)
                    line(state.backendConnected ? "connected" : "offline",
                         secondary: true,
                         color: state.backendConnected
                            ? LucidTheme.ok : LucidTheme.warn)
                }
                UsageStatusView(usage: state.usage)
                section("Workspace") {
                    line("layout: \(state.activeLayout)", secondary: false)
                    line(state.currentMachine, secondary: true)
                    line(state.currentDisplayDescription, secondary: true)
                }

                InputStatusPanelView(device: state.gazeState)
                InputStatusPanelView(device: state.emgState)
                InputStatusPanelView(device: state.silentSpeechState)
            }

            section("Last command") {
                line(state.lastCommand.isEmpty ? "—" : state.lastCommand,
                     secondary: false)
                if let result = state.lastActionResult {
                    line(result.detail,
                         secondary: true,
                         color: result.succeeded ? LucidTheme.ok : LucidTheme.danger)
                }
            }
        }
        .lucidPanel()
        // Re-check connectivity every time the dashboard opens, so the
        // connected/offline line reflects reality if the backend was started
        // or stopped since launch (docs/LOCAL_BACKEND_IPC.md).
        .task { await state.refreshStatus(from: backend) }
    }

    // MARK: - Small builders

    private func section(_ title: String,
                         @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
        )
    }

    private func line(_ text: String, secondary: Bool,
                      color: Color? = nil) -> some View {
        Text(text)
            .font(LucidTheme.bodyFont)
            .foregroundStyle(color ?? (secondary
                ? LucidTheme.textSecondary : LucidTheme.textPrimary))
            .lineLimit(1)
    }
}
