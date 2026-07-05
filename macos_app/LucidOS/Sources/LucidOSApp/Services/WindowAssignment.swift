// Deterministic assignment of windows (by role) to layout regions.
//
// Two passes, no LLM, fully transparent:
//   1. For each region, in order, claim the first unclaimed window whose role
//      matches one of that region's preferred roles (tried in order).
//   2. Fill any still-empty regions with the remaining windows in discovery
//      order.
// Positional: region i gets result[i]; a nil means that region stays empty
// (fewer windows than regions → partial layout).
//
// Pure integer/enum logic → unit-testable without AppKit.

import Foundation

enum ProfileLayoutPlan {
    /// Preferred roles per region, aligned to the order
    /// `LayoutRegionMapper` returns regions (left → right). Empty inner list
    /// = no preference. Presets not listed here get all-no-preference.
    static func regionPreferences(
        for preset: String, regionCount: Int
    ) -> [[WindowRole]] {
        let base: [[WindowRole]]
        switch preset {
        case "research":  // [sources, reading(primary), notes]
            base = [[.notes], [.browser, .pdfReading], [.ai]]
        case "coding":    // [terminal, editor(primary), reference]
            base = [[.terminal], [.code], [.browser, .pdfReading]]
        case "debugging": // [editor(primary), logs, reference]
            base = [[.code], [.terminal], [.browser, .pdfReading]]
        case "ai_workspace":  // [context, main(work), assistant]
            base = [[.notes], [.code, .other], [.ai]]
        case "reading":   // [document]
            base = [[.pdfReading, .browser]]
        case "focus":     // [main] — dominant/first, no role bias
            base = [[]]
        default:
            base = []
        }
        // Pad/truncate to exactly regionCount.
        var prefs = base
        if prefs.count < regionCount {
            prefs.append(contentsOf:
                Array(repeating: [], count: regionCount - prefs.count))
        } else if prefs.count > regionCount {
            prefs = Array(prefs.prefix(regionCount))
        }
        return prefs
    }
}

enum WindowAssignment {
    /// Map each region to a window index (or nil). `roles[i]` is the role of
    /// window i (discovery order). `regionPreferences` has one entry per
    /// region.
    static func assign(
        roles: [WindowRole], regionPreferences: [[WindowRole]]
    ) -> [Int?] {
        let regionCount = regionPreferences.count
        var result = [Int?](repeating: nil, count: regionCount)
        var claimed = Set<Int>()

        // Pass 1: satisfy each region's role preferences in order.
        for region in 0..<regionCount {
            for role in regionPreferences[region] {
                if let idx = roles.indices.first(where: {
                    !claimed.contains($0) && roles[$0] == role
                }) {
                    result[region] = idx
                    claimed.insert(idx)
                    break
                }
            }
        }

        // Pass 2: fill remaining regions in order with leftover windows.
        var leftovers = roles.indices.filter { !claimed.contains($0) }
            .makeIterator()
        for region in 0..<regionCount where result[region] == nil {
            if let idx = leftovers.next() { result[region] = idx }
        }
        return result
    }
}
