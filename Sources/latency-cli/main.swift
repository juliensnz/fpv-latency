// latency-cli <video> <source x,y,w,h> <display x,y,w,h>
// Regions are fractions of the decoded frame (0…1, origin top left), e.g. 0.1,0.3,0.2,0.3.
import CoreGraphics
import Foundation
import LatencyCore

func rect(_ s: String) -> CGRect? {
    let v = s.split(separator: ",").compactMap { Double($0) }
    return v.count == 4 ? CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) : nil
}

// or: latency-cli <export data.json>   (the app's debug export: re-analyses the brightness the phone read)
let args = CommandLine.arguments
let series: BrightnessSeries
if args.count == 2, args[1].hasSuffix(".json") {
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[1]))) as! [String: Any]
    let frames = json["frames"] as! [String: Any]
    series = BrightnessSeries(times: frames["time_s"] as! [Double], source: frames["source_luma"] as! [Double],
                              display: frames["goggles_luma"] as! [Double])
} else {
    guard args.count == 4, let src = rect(args[2]), let disp = rect(args[3]) else {
        print("usage: latency-cli <video> <source x,y,w,h> <display x,y,w,h>   (fractions of the frame)")
        print("       latency-cli <export data.json>")
        exit(2)
    }
    series = try await BrightnessReader.read(url: URL(fileURLWithPath: args[1]), source: src, display: disp)
}
let report = LatencyAnalyzer.analyze(series)
print(String(format: "%d frames, %.2f fps (%.2f ms per frame), deltas %.0f / %.0f", series.count, report.fps, report.frameMs,
             report.sourceDelta, report.displayDelta))
for p in report.pairs {
    let flags = (p.source.warnings + p.display.warnings).map(\.rawValue).joined(separator: ",")
    print(String(format: "%@ src %5d  disp %5d  first %6.1f  full %6.1f  avg %6.1f ms  %@", p.polarity.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0),
                 p.source.anchor, p.display.anchor, p.firstMs, p.fullMs, p.averageMs, flags))
}
for (name, s) in [("first", report.first), ("avg", report.average), ("full", report.full)] {
    guard let s else { continue }
    print(String(format: "%-5@ n=%d mean %.1f  median %.1f  min %.1f  max %.1f ms", name, s.count, s.mean, s.median, s.min, s.max))
}
if report.unmatchedSource > 0 { print("\(report.unmatchedSource) source transitions without a display match") }
for p in Polarity.allCases {
    let v = report.pairs(p).map(\.firstMs).sorted()
    if !v.isEmpty { print(String(format: "%@ first light median %.1f ms (%d flashes)", p.rawValue, v[v.count / 2], v.count)) }
}
print(String(format: "source settles in %.1f ms · %d clipped · %d flagged", report.sourceSettleMs, report.clippedPairs, report.flaggedPairs))
if let h = report.headline.summary {
    print(String(format: "HEADLINE first light %.1f ± %.1f ms (%d flashes%@)", h.mean, h.stdError, h.count,
                 report.headline.polarity.map { " · \($0.rawValue) only" } ?? ""))
}
