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
            // The source is fully lit in its first frame: read as lit for that whole frame, it started a frame
            // before. The goggles' first frame is a quarter of the way up: a quarter-frame before it. So first light
            // lands between 7 and 8 frames, full level at the ramp's top 10 frames after the source's first frame.
            XCTAssertGreaterThan(p.firstMs, 7 * frame, "\(p)")
            XCTAssertLessThan(p.firstMs, 8 * frame, "\(p)")
            XCTAssertEqual(p.fullMs, 11 * frame, accuracy: 0.01, "\(p)")
        }
    }

    func testSameFrameIsZero() {
        let src = Self.wave(frames: 600, period: 120, delay: 10, ramp: 0, low: 0, high: 200, noise: 1, seed: 3)
        let series = BrightnessSeries(times: (0..<600).map { Double($0) / 120 }, source: src, display: src)
        let r = LatencyAnalyzer.analyze(series)
        XCTAssertFalse(r.pairs.isEmpty)
        XCTAssertTrue(r.pairs.allSatisfy { abs($0.firstMs) < 1e-9 })
        // full level: the end of the frame the change happened in, one frame after its first light
        XCTAssertTrue(r.pairs.allSatisfy { abs($0.fullMs - 1000 / 120) < 1e-6 })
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

    /// A camera integrating light over a full-frame exposure, filming a step that lands anywhere within a frame:
    /// each frame's level is the share of its exposure spent after the step.
    static func integrated(frames: Int, fps: Double, steps: [Double], low: Double, high: Double, noise: Double, seed: UInt64) -> [Double] {
        var n = Noise(state: seed)
        let dt = 1 / fps
        return (0..<frames).map { i in
            let a = Double(i) * dt, b = a + dt   // exposure window of frame i
            var on = 0.0                          // time lit within [a, b): steps alternate on/off
            for (k, t) in steps.enumerated() where k % 2 == 0 {
                let off = k + 1 < steps.count ? steps[k + 1] : .infinity
                on += max(0, min(b, off) - max(a, t))
            }
            return low + (high - low) * on / dt + n.next(noise)
        }
    }

    func testSubFrameFirstLight() {
        // flashes at arbitrary sub-frame times, goggles 17.3 ms later: whole frames would read 16.7 or 20.8
        let fps = 240.0, n = 2400, delay = 0.0173
        let starts: [Double] = (0..<20).map { (k: Int) -> Double in
            let phase = Double(k * 37 % 100) / 100 / fps   // varied sub-frame phases
            return 0.1 + Double(k) * 0.5 + phase
        }
        let src = Self.integrated(frames: n, fps: fps, steps: starts, low: 20, high: 220, noise: 1, seed: 11)
        let disp = Self.integrated(frames: n, fps: fps, steps: starts.map { $0 + delay }, low: 40, high: 160, noise: 1.5, seed: 12)
        let r = LatencyAnalyzer.analyze(BrightnessSeries(times: (0..<n).map { Double($0) / fps }, source: src, display: disp))
        XCTAssertEqual(r.pairs.count, 20)
        XCTAssertEqual(r.first!.mean, delay * 1000, accuracy: 0.5)          // within half a millisecond, from 4.2 ms frames
        XCTAssertLessThan(r.first!.max - r.first!.min, 2.0)                 // and steady flash to flash
    }

    func testTransitionRunsCollapseToSteepestStep() {
        let x: [Double] = [0, 0, 10, 40, 50, 50, 50, 20, 0, 0]
        XCTAssertEqual(Transitions.detect(x, delta: 10, polarity: .rising), [3])
        XCTAssertEqual(Transitions.detect(x, delta: 10, polarity: .falling), [7])
        XCTAssertEqual(Transitions.spaced([1, 2, 5, 9], minSpacing: 3), [1, 5, 9])
    }
}
