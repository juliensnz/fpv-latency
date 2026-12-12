import Foundation

public enum EdgeWarning: String, Sendable, Codable {
    /// The step is small against the noise of the flat levels.
    case lowSNR
    /// The signal crosses the middle level more than once around the edge.
    case ambiguous
    /// The full level is never reached within the edge's window, or the ramp takes most of it.
    case slowRamp
    /// The level before or after the edge drifts.
    case unsteadyLevel
    /// Too few flat frames around the edge to measure its levels: the anchor is used for both ends.
    case uncharacterized
    /// The change starts from the video's white or black limit: its start stays hidden until it leaves that limit.
    case clipped
    /// A small change came first, then stalled, before the main one: light reflecting off the goggles (or the room
    /// lighting up), not their picture. First light is the start of the main change.
    case glare
}

/// One transition, measured: the first frame that leaves the old level and the first that reaches the new one.
public struct Edge: Sendable, Equatable {
    public let polarity: Polarity
    public let anchor: Int
    public let first: Int
    public let full: Int
    public let baseline: Double
    public let plateau: Double
    public let warnings: [EdgeWarning]
    /// How far the first-light frame had already moved towards the first level reached (0…1). The camera integrates
    /// light over its exposure, so a frame part-way there saw the change start part-way through its exposure: this
    /// is what places first light between frames.
    public var firstFraction: Double = 1
    public var characterized: Bool { !warnings.contains(.uncharacterized) }
}

/// Measures each transition from the flat levels around it (medians, robust noise estimate) rather than from the one
/// steepest step, so a ramp over several frames gives both its first light and its full level.
enum EdgeCharacterizer {
    static let levelWindow = 24      // frames used for each level, on each side
    static let rampGuard = 2         // frames next to the anchor never count as flat
    static let minFlat = 3
    static let minBandAbs = 0.5      // grey levels
    static let minBandFraction = 0.02
    static let driftK = 2.5
    static let snrMin = 6.0
    static let rampMaxFraction = 0.5
    static let tiltLimitFraction = 0.25
    static let tiltSigmaK = 2.0
    /// Luma at or past these is the video's limit (8-bit full range): nothing beyond them is seen.
    static let clipHigh = 250.0, clipLow = 3.0

    private struct Window {
        /// The first and last anchors of the transition: a screen may step in stages (a slow panel, a backlight).
        let anchor: Int, end: Int, polarity: Polarity, lo: Int, hi: Int
        let pre: [Double], post: [Double]
        var flat: Bool { pre.count >= EdgeCharacterizer.minFlat && post.count >= EdgeCharacterizer.minFlat }
    }

    /// `anchors` of both polarities for one signal. Anchors of the same polarity with none of the other between them
    /// and at most `maxGroup` frames apart are one transition in stages: measured from the first one's start to the
    /// last one's level. An edge whose levels step the wrong way is dropped.
    static func characterize(_ x: [Double], anchors: [(Int, Polarity)], sigmaK: Double, maxGroup: Int = 0) -> [Edge] {
        characterize(x, runs: anchors.map { (start: $0.0 - 1, anchor: $0.0, polarity: $0.1) }, sigmaK: sigmaK, maxGroup: maxGroup)
    }

    /// `runs`: each run of steps' start (the last frame still at the old level) and anchor.
    static func characterize(_ x: [Double], runs: [(start: Int, anchor: Int, polarity: Polarity)], sigmaK: Double,
                             maxGroup: Int = 0) -> [Edge] {
        var groups: [(start: Int, end: Int, rampStart: Int, polarity: Polarity)] = []
        for r in runs.sorted(by: { $0.anchor < $1.anchor }) {
            if let last = groups.last, last.polarity == r.polarity, r.anchor - last.end <= maxGroup {
                groups[groups.count - 1].end = r.anchor
            } else {
                groups.append((r.anchor, r.anchor, max(0, r.start), r.polarity))
            }
        }
        let windows: [Window] = groups.indices.map { k in
            let g = groups[k]
            let lo = k > 0 ? (groups[k - 1].end + g.start) / 2 + 1 : 0
            let hi = k + 1 < groups.count ? (g.end + groups[k + 1].start) / 2 + 1 : x.count
            // the old level ends where the ramp starts, which on a slow screen is frames before the steepest step
            let preEnd = max(lo, min(g.start - rampGuard, g.rampStart))
            let pre = Array(x[max(lo, preEnd - levelWindow)..<preEnd])
            let postStart = min(hi, g.end + rampGuard + 1)
            let post = Array(x[postStart..<min(hi, postStart + levelWindow)])
            return Window(anchor: g.start, end: g.end, polarity: g.polarity, lo: lo, hi: hi, pre: pre, post: post)
        }
        // noise pooled over every flat level of the signal: a floor for the local estimates
        let residuals = windows.filter(\.flat).flatMap { w in
            [w.pre, w.post].flatMap { seg in let m = median(seg); return seg.map { $0 - m } }
        }
        let globalSigma = residuals.isEmpty ? 0 : mad(residuals)

        return windows.compactMap { w in
            guard w.flat else {
                return Edge(polarity: w.polarity, anchor: w.anchor, first: w.anchor, full: w.anchor,
                            baseline: x[max(0, w.anchor - 1)], plateau: x[w.anchor], warnings: [.uncharacterized])
            }
            return measure(x, w, globalSigma: globalSigma, sigmaK: sigmaK)
        }
    }

    private static func measure(_ x: [Double], _ w: Window, globalSigma: Double, sigmaK: Double) -> Edge? {
        let s = w.polarity.sign
        let baseline = median(w.pre), plateau = median(w.post)
        let amplitude = (plateau - baseline) * s
        guard amplitude > 0 else { return nil }
        let localSigma = max(mad(w.pre.map { $0 - baseline }), mad(w.post.map { $0 - plateau }))
        let sigma = max(localSigma, globalSigma)
        let band = max(sigmaK * sigma, minBandFraction * amplitude, minBandAbs)
        let tiltPre = tilt(w.pre), tiltPost = tilt(w.post)
        let firstBand = max(band, driftK * tiltPre)
        let firstThreshold = baseline + s * firstBand
        let fullThreshold = plateau - s * band
        func beyond(_ v: Double, _ t: Double) -> Bool { (v - t) * s > 0 }
        func reached(_ v: Double, _ t: Double) -> Bool { (v - t) * s >= 0 }

        var warnings: [EdgeWarning] = []
        // first light: the start of the run past the first threshold that holds the anchor (or the next one after it)
        var first = w.anchor
        if beyond(x[w.anchor], firstThreshold) {
            while first - 1 >= w.lo, beyond(x[first - 1], firstThreshold) { first -= 1 }
        } else if let f = (w.anchor..<w.hi).first(where: { beyond(x[$0], firstThreshold) }) {
            first = f
        }
        var full = w.hi - 1
        if let f = (first..<w.hi).first(where: { reached(x[$0], fullThreshold) }) { full = f } else { warnings.append(.slowRamp) }
        first = min(first, w.anchor)
        full = max(full, w.anchor)

        // first light is the start of the main climb: from the first frame past half-way, walk back while each frame
        // still moved on from the one before. A small early change that stalls (glare off the goggles, the room
        // lighting up with the flash) is not the picture changing.
        let half = baseline + s * amplitude / 2
        var climbStart = first
        if let m = (first..<w.hi).first(where: { (x[$0] - half) * s >= 0 }) {
            let moving = max(3 * sigma, 1.0)
            var k = m
            while k - 2 >= w.lo, (x[k - 1] - x[k - 2]) * s > moving { k -= 1 }
            if k > first + 1 { warnings.append(.glare) }
            climbStart = max(first, k)
        }
        first = climbStart
        // only the level the change starts from matters for first light: past the limit, its start is hidden
        if baseline >= clipHigh || baseline <= clipLow { warnings.append(.clipped) }

        if sigma > 0, amplitude / sigma < snrMin { warnings.append(.lowSNR) }
        let mid = (baseline + plateau) / 2
        var crossings = 0
        for i in (w.lo + 1)..<w.hi where (x[i - 1] - mid) * (x[i] - mid) < 0 || (x[i] == mid && x[i - 1] != mid) { crossings += 1 }
        if crossings > 1 { warnings.append(.ambiguous) }
        if !warnings.contains(.slowRamp), Double(full - first) > rampMaxFraction * Double(w.hi - w.lo) { warnings.append(.slowRamp) }
        if max(tiltPre, tiltPost) > max(tiltLimitFraction * amplitude, tiltSigmaK * sigma) { warnings.append(.unsteadyLevel) }
        return Edge(polarity: w.polarity, anchor: w.anchor, first: first, full: full,
                    baseline: baseline, plateau: plateau, warnings: warnings,
                    firstFraction: fraction(x, first: first, baseline: first > 0 ? (warnings.contains(.glare) ? x[first - 1] : baseline) : baseline,
                                            sign: s, hi: w.hi))
    }

    /// The first-light frame's share of the first level the change reaches: the level where the climb from first
    /// light first stalls (a screen that steps in stages stalls between them), so a sub-frame step and a staged one
    /// are read alike.
    static func fraction(_ x: [Double], first: Int, baseline: Double, sign s: Double, hi: Int) -> Double {
        // climb while each step is at least a fifth of the biggest one so far
        var k = first, biggest = (x[first] - baseline) * s
        while k + 1 < hi {
            let step = (x[k + 1] - x[k]) * s
            guard step > 0, step >= 0.2 * biggest else { break }
            biggest = max(biggest, step); k += 1
        }
        let reach = (x[k] - baseline) * s
        guard reach > 0 else { return 1 }
        return min(1, max(0, (x[first] - baseline) * s / reach))
    }

    /// How far a flat level drifts: its last quarter's median against its first quarter's.
    static func tilt(_ seg: [Double]) -> Double {
        let q = max(2, seg.count / 4)
        guard seg.count >= 2 else { return 0 }
        return abs(median(Array(seg.suffix(q))) - median(Array(seg.prefix(q))))
    }
}

func median(_ v: [Double]) -> Double {
    guard !v.isEmpty else { return 0 }
    let s = v.sorted(), n = s.count
    return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
}

/// Median absolute deviation, scaled to a standard deviation for Gaussian noise.
func mad(_ v: [Double]) -> Double {
    let m = median(v)
    return 1.4826 * median(v.map { abs($0 - m) })
}
