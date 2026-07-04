// Passive mode: the tiny always-visible status bar.
// Shows: LucidOS · model/provider · layout · input status dots.

import SwiftUI

struct PassiveOverlayView: View {
    @EnvironmentObject private var state: OverlayState

    var body: some View {
        HStack(spacing: 10) {
            Text("LucidOS")
                .font(LucidTheme.titleFont)
                .foregroundStyle(LucidTheme.accent)

            divider

            Text("\(state.modelStatus.providerName) · \(state.modelStatus.modelName)")
                .foregroundStyle(LucidTheme.textPrimary)

            divider

            Text(state.activeLayout)
                .foregroundStyle(LucidTheme.textSecondary)

            divider

            HStack(spacing: 6) {
                statusDot(for: state.keyboardState)
                statusDot(for: state.gazeState)
                statusDot(for: state.emgState)
                statusDot(for: state.silentSpeechState)
            }
        }
        .font(LucidTheme.statusFont)
        .frame(height: LucidTheme.passiveBarHeight)
        .lucidPanel()
        .onTapGesture { state.openCommandMode() }
        .help("Option+Space opens the command bar; click to cycle modes")
    }

    private var divider: some View {
        Text("·").foregroundStyle(LucidTheme.textSecondary.opacity(0.5))
    }

    private func statusDot(for device: InputDeviceState) -> some View {
        Circle()
            .fill(color(for: device.availability))
            .frame(width: 6, height: 6)
            .help("\(device.name): \(device.detail)")
    }

    private func color(for availability: InputDeviceAvailability) -> Color {
        switch availability {
        case .active: return LucidTheme.ok
        case .stub: return LucidTheme.stub
        case .disconnected: return LucidTheme.danger
        }
    }
}
