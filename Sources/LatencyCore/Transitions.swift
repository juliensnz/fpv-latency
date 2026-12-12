import Foundation

/// Which way the brightness steps: dark to light or light to dark.
public enum Polarity: String, Sendable, CaseIterable, Codable {
    case rising, falling
    var sign: Double { self == .rising ? 1 : -1 }
}

/// Finds where a brightness signal steps by at least `delta` from one frame to the next.
enum Transitions {
    /// A run of consecutive steps of at least `delta` (in `polarity`'s direction) is one transition; it is placed at the
    /// frame right after the steepest step of the run (the anchor).
    static func detect(_ x: [Double], delta: Double, polarity: Polarity) -> [Int] { runs(x, delta: delta, polarity: polarity).map(\.anchor) }

    /// Each run's anchor, and its start: the last frame before its first step, still at the old level.
    static func runs(_ x: [Double], delta: Double, polarity: Polarity) -> [(start: Int, anchor: Int)] {
        guard x.count > 1, delta > 0 else { return [] }
        var out: [(start: Int, anchor: Int)] = []
        var start = -1, best = -1
        var bestStep = -Double.infinity
        for i in 0..<(x.count - 1) {
            let step = (x[i + 1] - x[i]) * polarity.sign
            if step >= delta {
                if start < 0 { start = i }
                if best < 0 || step > bestStep { best = i; bestStep = step }
            } else if best >= 0 {
                out.append((start, best + 1))
                start = -1; best = -1; bestStep = -.infinity
            }
        }
        if best >= 0 { out.append((start, best + 1)) }
        return out
    }

    /// Keeps a frame only if it is at least `minSpacing` frames after the last one kept.
    static func spaced(_ frames: [Int], minSpacing: Int) -> [Int] {
        guard minSpacing > 1 else { return frames }
        var kept: [Int] = []
        for f in frames where kept.last.map({ f - $0 >= minSpacing }) ?? true { kept.append(f) }
        return kept
    }

    /// The step a transition must reach when none is given: 10 % of the signal's range, at least 5 grey levels.
    static func autoDelta(_ x: [Double]) -> Double {
        guard let lo = x.min(), let hi = x.max() else { return 5 }
        return max(5, (0.1 * (hi - lo)).rounded())
    }
}
