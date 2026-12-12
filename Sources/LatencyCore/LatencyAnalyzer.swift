import Foundation

/// The brightness of the two regions in every frame of a recording, with each frame's presentation time.
public struct BrightnessSeries: Sendable, Codable {
    public var times: [Double]
    public var source: [Double]
    public var display: [Double]
    public init(times: [Double], source: [Double], display: [Double]) {
        self.times = times; self.source = source; self.display = display
    }
    public var count: Int { min(times.count, source.count, display.count) }
    /// Frames per second from the timestamps (the container's figure is not trusted).
    public var fps: Double {
        guard count > 1, let a = times.first, let b = times.last, b > a else { return 0 }
        return Double(count - 1) / (b - a)
    }
}

public struct AnalysisSettings: Sendable {
    /// Smallest frame-to-frame step that counts as a transition; nil: 10 % of each signal's range (at least 5).
    public var minDelta: Double? = nil
    public var minSpacing: Int = 1
    /// The band around each level, in noise standard deviations.
    public var sigmaK: Double = 3
    /// Longest latency accepted when pairing, in seconds; nil: half the source's flash period.
    public var maxLatency: Double? = nil
    public var polarities: [Polarity] = Polarity.allCases
    public init() {}
}

/// One source transition and the display's matching one.
public struct LatencyPair: Sendable {
    public let source: Edge
    public let display: Edge
    /// From the source's first light to the display's first light.
    public let firstMs: Double
    /// From the source's first light to the display's full level.
    public let fullMs: Double
    public var averageMs: Double { (firstMs + fullMs) / 2 }
    public var polarity: Polarity { source.polarity }
}

public struct LatencySummary: Sendable {
    public let count: Int, mean: Double, min: Double, max: Double, median: Double
    init?(_ v: [Double]) {
        guard !v.isEmpty else { return nil }
        count = v.count; mean = v.reduce(0, +) / Double(v.count)
        min = v.min()!; max = v.max()!; median = LatencyCore.median(v)
    }
}

public struct LatencyReport: Sendable {
    public let pairs: [LatencyPair]
    public let sourceEdges: [Edge]
    public let displayEdges: [Edge]
    public let unmatchedSource: Int
    public let fps: Double
    public let sourceDelta: Double
    public let displayDelta: Double
    public let maxLatency: Double
    /// Each frame's time, regularized (see `LatencyAnalyzer.regularized`): what every figure is computed from.
    public let times: [Double]
    public var first: LatencySummary? { LatencySummary(pairs.map(\.firstMs)) }
    public var average: LatencySummary? { LatencySummary(pairs.map(\.averageMs)) }
    public var full: LatencySummary? { LatencySummary(pairs.map(\.fullMs)) }
    public func pairs(_ p: Polarity) -> [LatencyPair] { pairs.filter { $0.polarity == p } }
    /// One frame, in milliseconds: the resolution of every figure.
    public var frameMs: Double { fps > 0 ? 1000 / fps : 0 }
    /// How long the source itself takes from first light to its full level (median): ~0 for an LED, tens of ms for
    /// many screens. The full-frame figure includes it.
    public var sourceSettleMs: Double {
        let v = pairs.filter { $0.source.characterized }.map { (times[$0.source.full] - times[$0.source.first]) * 1000 }
        return v.isEmpty ? 0 : median(v)
    }
    /// Flashes whose goggle or source level sits at the video's white or black limit.
    public var clippedPairs: Int { pairs.filter { ($0.source.warnings + $0.display.warnings).contains(.clipped) }.count }
    public var flaggedPairs: Int { pairs.filter { !$0.source.warnings.isEmpty || !$0.display.warnings.isEmpty }.count }
}

public enum LatencyAnalyzer {
    public static func analyze(_ series: BrightnessSeries, settings: AnalysisSettings = AnalysisSettings()) -> LatencyReport {
        let n = series.count
        let t = regularized(Array(series.times.prefix(n)))
        let src = Array(series.source.prefix(n)), disp = Array(series.display.prefix(n))
        let srcDelta = settings.minDelta ?? Transitions.autoDelta(src)
        let dispDelta = settings.minDelta ?? Transitions.autoDelta(disp)

        // a transition in stages (some screens step, then settle) can show several steps: those within 150 ms are one
        let maxGroup = max(2, Int((0.15 * (series.fps > 0 ? series.fps : 240)).rounded()))
        func edges(_ x: [Double], _ delta: Double) -> [Edge] {
            let runs = settings.polarities.flatMap { p in
                Transitions.runs(x, delta: delta, polarity: p).map { (start: $0.start, anchor: $0.anchor, polarity: p) }
            }
            return EdgeCharacterizer.characterize(x, runs: runs, sigmaK: settings.sigmaK, maxGroup: max(maxGroup, settings.minSpacing))
        }
        let srcEdges = edges(src, srcDelta), dispEdges = edges(disp, dispDelta)
        let maxLatency = settings.maxLatency ?? autoMaxLatency(srcEdges, times: t)

        var pairs: [LatencyPair] = []
        var unmatched = 0
        for p in settings.polarities {
            let s = srcEdges.filter { $0.polarity == p }, d = dispEdges.filter { $0.polarity == p }
            var j = 0
            for e in s {
                while j < d.count, d[j].first < e.first { j += 1 }  // first light: the steepest step moves around on a ramp
                guard j < d.count, maxLatency <= 0 || t[d[j].first] - t[e.first] <= maxLatency else { unmatched += 1; continue }
                pairs.append(pair(e, d[j], t))
                j += 1
            }
        }
        pairs.sort { $0.source.anchor < $1.source.anchor }
        return LatencyReport(pairs: pairs, sourceEdges: srcEdges, displayEdges: dispEdges, unmatchedSource: unmatched,
                             fps: series.fps, sourceDelta: srcDelta, displayDelta: dispDelta, maxLatency: maxLatency, times: t)
    }

    /// A .mov's timescale often can't hold the frame interval (1/240 s in 1/600 s ticks), so timestamps come rounded,
    /// up to a tick off. When no frame was dropped (every interval within half of the median), the frames are evenly
    /// spaced: use the mean interval instead. Otherwise keep the timestamps, gaps and all.
    static func regularized(_ t: [Double]) -> [Double] {
        guard t.count > 2, let first = t.first, let last = t.last, last > first else { return t }
        let steps = zip(t, t.dropFirst()).map { $1 - $0 }
        let m = median(steps)
        guard m > 0, steps.allSatisfy({ abs($0 - m) <= 0.5 * m }) else { return t }
        let mean = (last - first) / Double(t.count - 1)
        return t.indices.map { first + Double($0) * mean }
    }

    /// Both ends measured from the source's first light, so the full figure is never below the first one (the
    /// original tool's definition). A slow source screen adds its own settling time to the full figure: see
    /// `LatencyReport.sourceSettleMs`. An edge that could not be characterised falls back to the anchors.
    static func pair(_ s: Edge, _ d: Edge, _ t: [Double]) -> LatencyPair {
        guard s.characterized, d.characterized else {
            let ms = (t[d.anchor] - t[s.anchor]) * 1000
            return LatencyPair(source: s, display: d, firstMs: ms, fullMs: ms)
        }
        return LatencyPair(source: s, display: d, firstMs: (t[d.first] - t[s.first]) * 1000, fullMs: (t[d.full] - t[s.first]) * 1000)
    }

    /// Half the source's mean flash period (rising to rising), or 0 (no limit) with fewer than two flashes.
    static func autoMaxLatency(_ edges: [Edge], times t: [Double]) -> Double {
        let periods = Polarity.allCases.flatMap { p -> [Double] in
            let a = edges.filter { $0.polarity == p }.map(\.anchor)
            return zip(a, a.dropFirst()).map { t[$1] - t[$0] }
        }
        guard !periods.isEmpty else { return 0 }
        return 0.5 * periods.reduce(0, +) / Double(periods.count)
    }
}
