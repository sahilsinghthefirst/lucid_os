// Maps a LucidOS layout preset to a list of target rectangles inside a
// bounds rect.
//
// Pure geometry, no AppKit — fully unit-testable. The bounds rect is the
// already-safe-margined target area, in whatever coordinate space the caller
// uses (the WindowLayoutExecutor passes CoreGraphics top-left global coords;
// tests pass a simple 0-origin rect). Regions are laid out left→right as
// full-height columns, mirroring backend/lucidos/layout_engine/presets.py.

import CoreGraphics

struct LayoutRegionMapper {

    /// (xFraction, widthFraction) columns; height is always the full bounds.
    /// Kept in sync with the backend presets, plus `reading`/`focus` which
    /// are single-window presets used by desktop control.
    private static let columnFractions: [String: [(x: Double, width: Double)]] = [
        "two_column_16_9": [(0.0, 0.5), (0.5, 0.5)],
        "three_column": [(0.0, 1.0 / 3.0), (1.0 / 3.0, 1.0 / 3.0), (2.0 / 3.0, 1.0 / 3.0)],
        "coding": [(0.0, 0.22), (0.22, 0.50), (0.72, 0.28)],
        "research": [(0.0, 0.20), (0.20, 0.48), (0.68, 0.32)],
        "ai_workspace": [(0.0, 0.18), (0.18, 0.52), (0.70, 0.30)],
        "pdf_notes": [(0.0, 0.55), (0.55, 0.45)],
        "debugging": [(0.0, 0.45), (0.45, 0.25), (0.70, 0.30)],
        "compact_travel": [(0.0, 0.62), (0.62, 0.38)],
        // Single-window presets:
        "reading": [(0.20, 0.60)],   // one centered reading pane
        "focus": [(0.25, 0.50)],     // one centered focused window
    ]

    /// Fallback when a preset name isn't recognized: a simple two-column split.
    static let fallbackPreset = "two_column_16_9"

    func regions(for preset: String, in bounds: CGRect) -> [CGRect] {
        let fractions = Self.columnFractions[preset]
            ?? Self.columnFractions[Self.fallbackPreset]!
        return fractions.map { column in
            CGRect(
                x: bounds.minX + column.x * bounds.width,
                y: bounds.minY,
                width: column.width * bounds.width,
                height: bounds.height
            )
        }
    }

    /// Whether this preset drives window movement (all mapped presets do;
    /// used by callers to decide if a layout command should move windows).
    func supports(preset: String) -> Bool {
        Self.columnFractions[preset] != nil
    }
}
