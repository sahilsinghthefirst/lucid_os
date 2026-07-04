// Root of the overlay UI: fills the workspace screen, positions the mode
// chrome, and keeps everything except the chrome click-through-friendly by
// simply not drawing anywhere else.
//
// Placement: passive bar top-center (out of the work area); command panel
// centered in the middle third; dashboard centered. On a 32:9 display the
// center third is roughly one 16:9 monitor's width — comfortable to read
// without head-turning (docs/MACOS_OVERLAY_PLAN.md).
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import SwiftUI

struct RootOverlayView: View {
    @EnvironmentObject private var state: OverlayState

    var body: some View {
        ZStack {
            // No background: the desktop stays fully visible.
            switch state.mode {
            case .passive:
                VStack {
                    PassiveOverlayView()
                        .padding(.top, 8)
                    Spacer()
                }
            case .command:
                CommandOverlayView()
                    .frame(maxWidth: 640)
            case .expandedDashboard:
                ExpandedDashboardView()
                    .frame(maxWidth: 900)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(.dark)
    }
}
