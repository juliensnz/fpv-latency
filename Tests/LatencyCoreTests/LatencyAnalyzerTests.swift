import XCTest
@testable import LatencyCore

final class LatencyAnalyzerTests: XCTestCase {
    /// Deterministic noise.
    struct Noise {
        var state: UInt64 = 0x9E3779B97F4A7C15
        mutating func next(_ amplitude: Double) -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return (Double(state >> 11) / Double(1 << 53) - 0.5) * 2 * amplitude
        }
    }

    /// A square wave of `period` frames, each edge a linear ramp over `ramp` frames starting at `delay` after the nominal edge.
    static func wave(frames: Int, period: Int, delay: Int, ramp: Int, low: Double, high: Double, noise: Double, seed: UInt64) -> [Double] {
        var n = Noise(state: seed)
        return (0..<frames).map { i in
            let k = i - delay
            let phase = ((k % period) + period) % period
            let half = period / 2
            let level: Double
            if phase < half { level = phase < ramp ? Double(phase + 1) / Double(ramp + 1) : 1 } // rising part
            else { let p = phase - half; level = p < ramp ? 1 - Double(p + 1) / Double(ramp + 1) : 0 }
            return low + (high - low) * (k < 0 ? 0 : level) + n.next(noise)
        }
    }

    func testDelayedDisplayWithRamp() {
        let fps = 240.0, frames = 2400, period = 240
        let src = Self.wave(frames: frames, period: period, delay: 30, ramp: 0, low: 20, high: 220, noise: 2, seed: 1)
        // display: 7 frames late, 3-frame ramp, dimmer and noisier
        let disp = Self.wave(frames: frames, period: period, delay: 37, ramp: 3, low: 40, high: 140, noise: 3, seed: 2)
        let series = BrightnessSeries(times: (0..<frames).map { Double($0) / fps }, source: src, display: disp)
        let r = LatencyAnalyzer.analyze(series)
        XCTAssertEqual(r.fps, fps, accuracy: 0.01)
        XCTAssertEqual(r.pairs(.rising).count, 10)
        XCTAssertEqual(r.pairs(.falling).count, 10)
        XCTAssertEqual(r.unmatchedSource, 0)
        let frame = 1000 / fps
        for p in r.pairs {
            // first light one frame into the ramp (7 late), full level at its top (7 + 3)
            XCTAssertEqual(p.firstMs, 7 * frame, accuracy: 0.01, "\(p)")
            XCTAssertEqual(p.fullMs, 10 * frame, accuracy: 0.01, "\(p)")
        }
        XCTAssertEqual(r.average!.median, 8.5 * frame, accuracy: 0.01)
    }

    func testSameFrameIsZero() {
        let src = Self.wave(frames: 600, period: 120, delay: 10, ramp: 0, low: 0, high: 200, noise: 1, seed: 3)
        let series = BrightnessSeries(times: (0..<600).map { Double($0) / 120 }, source: src, display: src)
        let r = LatencyAnalyzer.analyze(series)
        XCTAssertFalse(r.pairs.isEmpty)
        XCTAssertTrue(r.pairs.allSatisfy { $0.firstMs == 0 && $0.fullMs == 0 })
    }

    func testMaxLatencyRejectsFarMatches() {
        // display lags by more than half a period: every source edge is left unmatched rather than paired with the wrong one
        let src = Self.wave(frames: 1200, period: 120, delay: 10, ramp: 0, low: 0, high: 200, noise: 1, seed: 4)
        let disp = Self.wave(frames: 1200, period: 120, delay: 80, ramp: 0, low: 0, high: 200, noise: 1, seed: 5)
        let r = LatencyAnalyzer.analyze(BrightnessSeries(times: (0..<1200).map { Double($0) / 240 }, source: src, display: disp))
        XCTAssertEqual(r.maxLatency, 0.25, accuracy: 0.001)
        // 70 frames late with a 60-frame limit: every same-polarity match is rejected
        XCTAssertTrue(r.pairs.isEmpty)
        XCTAssertGreaterThan(r.unmatchedSource, 0)
    }

    func testRoundedTimestampsAreRegularized() {
        // 240 fps stored in 1/600 s ticks: intervals alternate 2 and 3 ticks
        let t = (0...960).map { (Double($0) * 2.5).rounded(.down) / 600 }
        let r = LatencyAnalyzer.regularized(t)
        XCTAssertEqual(r[6] - r[1], 5.0 / 240, accuracy: 1e-9)  // raw: 12 ticks, 20.0 ms instead of 20.8
        // a dropped frame keeps the real timestamps
        let gap = [0, 1, 2, 4, 5].map { Double($0) / 240 }
        XCTAssertEqual(LatencyAnalyzer.regularized(gap), gap)
    }

    func testStagedTransitionIsOneFlash() {
        // a screen that steps halfway up, dips, then climbs to full 10 frames later (seen on a real monitor)
        let fps = 240.0, n = 2400, period = 240
        var n0 = Noise(state: 7), n1 = Noise(state: 8)
        func staged(_ i: Int, delay: Int) -> Double {
            let k = i - delay, ph = ((k % period) + period) % period
            if k < 0 { return 20 }
            if ph < 10 { return 130 - Double(ph) }      // first stage, sagging
            if ph < period / 2 { return 225 }
            let q = ph - period / 2
            return q < 8 ? 225 - Double(q + 1) * 25 : 20 // slow fall over 8 frames
        }
        let src = (0..<n).map { staged($0, delay: 30) + n0.next(1) }
        let disp = (0..<n).map { staged($0, delay: 35) + n1.next(1) }
        let r = LatencyAnalyzer.analyze(BrightnessSeries(times: (0..<n).map { Double($0) / fps }, source: src, display: disp))
        XCTAssertEqual(r.pairs.count, 20, "disp \(r.displayEdges.filter { $0.anchor > 1500 && $0.anchor < 1720 }.map { "\($0.polarity.rawValue) a\($0.anchor) f\($0.first) F\($0.full) \($0.warnings)" }) src \(r.sourceEdges.filter { $0.anchor > 1500 && $0.anchor < 1720 }.map { "\($0.polarity.rawValue) a\($0.anchor) f\($0.first) F\($0.full)" })")  // one per edge, not one per stage
        XCTAssertEqual(r.first!.median, 5 * 1000 / fps, accuracy: 0.01)
        XCTAssertGreaterThan(r.sourceSettleMs, 30)         // the source's own two stages
    }

    func testTransitionRunsCollapseToSteepestStep() {
        let x: [Double] = [0, 0, 10, 40, 50, 50, 50, 20, 0, 0]
        XCTAssertEqual(Transitions.detect(x, delta: 10, polarity: .rising), [3])
        XCTAssertEqual(Transitions.detect(x, delta: 10, polarity: .falling), [7])
        XCTAssertEqual(Transitions.spaced([1, 2, 5, 9], minSpacing: 3), [1, 5, 9])
    }
}
