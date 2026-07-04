// Dummy input panel for a future modality (gaze / EMG / silent speech).
//
// Deliberately honest UI: stubs are labeled as stubs with their roadmap
// stage, so the dashboard never implies hardware that isn't there.

import SwiftUI

struct InputStatusPanelView: View {
    let device: InputDeviceState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(device.name)
                    .font(LucidTheme.statusFont)
                    .foregroundStyle(LucidTheme.textSecondary)
                if device.availability == .stub {
                    Text("STUB")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(LucidTheme.stub.opacity(0.3),
                                    in: RoundedRectangle(cornerRadius: 3))
                        .foregroundStyle(LucidTheme.textSecondary)
                }
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(statusText)
                    .font(LucidTheme.bodyFont)
                    .foregroundStyle(LucidTheme.textPrimary)
            }

            Text(device.detail)
                .font(LucidTheme.statusFont)
                .foregroundStyle(LucidTheme.textSecondary)
                .lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
        )
    }

    private var color: Color {
        switch device.availability {
        case .active: return LucidTheme.ok
        case .stub: return LucidTheme.stub
        case .disconnected: return LucidTheme.danger
        }
    }

    private var statusText: String {
        switch device.availability {
        case .active: return "active"
        case .stub: return "not yet implemented"
        case .disconnected: return "disconnected"
        }
    }
}
