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
                    line("hotkey: \(state.hotkeyStatus.label)",
                         secondary: true,
                         color: state.hotkeyStatus.isGlobal
                            ? LucidTheme.ok : LucidTheme.warn)
                    line("router: \(state.routerDescription)", secondary: true)
                }
                UsageStatusView(usage: state.usage)
                section("Workspace") {
                    line("profile: \(state.activeProfile)", secondary: false)
                    line("layout: \(state.activeLayout)", secondary: true)
                    line("readability: \(state.readabilityDensity.label)",
                         secondary: true)
                    line(state.currentDisplayDescription, secondary: true)
                }

                InputStatusPanelView(device: state.gazeState)
                InputStatusPanelView(device: state.emgState)
                InputStatusPanelView(device: state.silentSpeechState)
            }

            profilesPanel

            notesPanel

            desktopControlPanel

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
        // or stopped since launch (docs/LOCAL_BACKEND_IPC.md). Also refresh
        // the Accessibility/target-display lines.
        .task {
            await state.refreshStatus(from: backend)
            await state.loadProfiles(from: backend)
            state.refreshDesktopControlStatus()
        }
    }

    // MARK: - Profiles panel

    private var profilesPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Viewing Profiles")
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)

            line("active: \(state.activeProfile)", secondary: false,
                 color: LucidTheme.accent)

            // Wrapping row of profile buttons.
            let columns = [GridItem(.adaptive(minimum: 96), spacing: 6)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(state.availableProfiles) { profile in
                    Button {
                        Task { await state.applyProfile(id: profile.id, backend: backend) }
                    } label: {
                        Text(profile.name)
                            .font(LucidTheme.statusFont)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(profile.id == state.activeProfile
                                          ? LucidTheme.accent.opacity(0.25)
                                          : Color.white.opacity(0.06))
                            )
                            .foregroundStyle(profile.id == state.activeProfile
                                             ? LucidTheme.accent
                                             : LucidTheme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .help(profile.useCase)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
        )
    }

    // MARK: - Notes panel

    private var notesPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Notes")
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)

            line(state.notesStatus.configured ? "configured" : "using default dev folder",
                 secondary: false,
                 color: state.notesStatus.configured ? LucidTheme.ok : LucidTheme.warn)
            line("root: \(state.notesStatus.notesRoot)", secondary: true)
            line("default note: \(state.notesStatus.defaultNote)", secondary: true)
            if state.notesStatus.autoAppend {
                line("auto-append: on", secondary: true, color: LucidTheme.warn)
            }
            if let result = state.notesStatus.lastNoteResult {
                line("last: \(result.created ? "created" : "appended") "
                     + "\(result.relativePath)", secondary: true,
                     color: LucidTheme.ok)
            }
            if !state.notesStatus.configured {
                Text("Set LUCIDOS_NOTES_ROOT to write into your own vault; "
                     + "otherwise notes go to a temporary dev folder.")
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.warn)
                    .lineLimit(3)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
        )
    }

    // MARK: - Desktop control panel

    private var desktopControlPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Desktop Control")
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.textSecondary)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { state.desktopControlEnabled },
                    set: { state.setDesktopControl(enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            line(state.desktopControlEnabled ? "On" : "Off",
                 secondary: false,
                 color: state.desktopControlEnabled ? LucidTheme.warn : LucidTheme.textSecondary)

            line("Accessibility: \(state.accessibilityStatus.label)",
                 secondary: true,
                 color: accessibilityColor)

            if !state.desktopTargetDisplay.isEmpty {
                line("Display: \(state.desktopTargetDisplay)", secondary: true)
            }
            if !state.lastDesktopControlResult.isEmpty {
                Text(state.lastDesktopControlResult)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.textSecondary)
                    .lineLimit(3)
            }
            if state.desktopControlEnabled {
                Text(DesktopControlSettings.warningText)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.warn)
                    .lineLimit(4)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
        )
    }

    private var accessibilityColor: Color {
        switch state.accessibilityStatus {
        case .granted: return LucidTheme.ok
        case .missing: return LucidTheme.danger
        case .unknown: return LucidTheme.textSecondary
        }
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
