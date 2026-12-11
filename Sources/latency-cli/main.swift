// latency-cli <video> <source x,y,w,h> <display x,y,w,h>
// Regions are fractions of the decoded frame (0…1, origin top left), e.g. 0.1,0.3,0.2,0.3.
import CoreGraphics
import Foundation
import LatencyCore

func rect(_ s: String) -> CGRect? {
    let v = s.split(separator: ",").compactMap { Double($0) }
    return v.count == 4 ? CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) : nil
}

let args = CommandLine.arguments
guard args.count == 4, let src = rect(args[2]), let disp = rect(args[3]) else {
    print("usage: latency-cli <video> <source x,y,w,h> <display x,y,w,h>   (fractions of the frame)")
    exit(2)
}
let series = try await BrightnessReader.read(url: URL(fileURLWithPath: args[1]), source: src, display: disp)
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
