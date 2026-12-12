import AVFoundation
import LatencyCore
import UIKit

/// Everything needed to replay or check a measurement elsewhere: the video, plus one JSON file with the device and
/// camera format, the regions, every frame's brightness and each flash's edges and figures, and a CSV of the flashes.
enum DebugExport {
    static func files(video: URL, regions: Regions, series: BrightnessSeries, report: LatencyReport) async -> [URL] {
        let base = video.deletingPathExtension().lastPathComponent
        let dir = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var out = [video]
        let json = dir.appending(path: "\(base) data.json")
        if let data = try? await payload(video: video, regions: regions, series: series, report: report),
           (try? data.write(to: json)) != nil { out.append(json) }
        let csv = dir.appending(path: "\(base) flashes.csv")
        if (try? self.csv(report).write(to: csv, atomically: true, encoding: .utf8)) != nil { out.append(csv) }
        return out
    }

    static func csv(_ r: LatencyReport) -> String {
        var lines = ["flash,polarity,source_anchor,source_first,display_anchor,display_first,display_full,first_ms,average_ms,full_ms,warnings"]
        for (i, p) in r.pairs.enumerated() {
            let w = (p.source.warnings.map { "source:\($0.rawValue)" } + p.display.warnings.map { "goggles:\($0.rawValue)" }).joined(separator: " ")
            lines.append([String(i + 1), p.polarity.rawValue, "\(p.source.anchor)", "\(p.source.first)", "\(p.display.anchor)",
                          "\(p.display.first)", "\(p.display.full)", fmt(p.firstMs), fmt(p.averageMs), fmt(p.fullMs), w].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func fmt(_ v: Double) -> String { String(format: "%.3f", v) }

    private static func payload(video: URL, regions: Regions, series: BrightnessSeries, report: LatencyReport) async throws -> Data {
        let asset = AVURLAsset(url: video)
        let track = try await asset.loadTracks(withMediaType: .video).first
        let size = try await track?.load(.naturalSize) ?? .zero
        let nominal = try await track?.load(.nominalFrameRate) ?? 0
        let timescale = try await track?.load(.naturalTimeScale) ?? 0
        func edge(_ e: LatencyCore.Edge) -> [String: Any] {
            let w: [String] = e.warnings.map(\.rawValue)
            return ["polarity": e.polarity.rawValue, "anchor": e.anchor, "first": e.first, "full": e.full,
                    "baseline": e.baseline, "plateau": e.plateau, "warnings": w]
        }
        func rect(_ r: CGRect?) -> Any { r.map { ["x": $0.minX, "y": $0.minY, "w": $0.width, "h": $0.height] } ?? NSNull() }
        let info = Bundle.main.infoDictionary
        var machine = utsname(); uname(&machine)
        let model = withUnsafeBytes(of: &machine.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        func summary(_ x: LatencySummary?) -> Any {
            guard let x else { return NSNull() }
            return ["mean": x.mean, "median": x.median, "min": x.min, "max": x.max] as [String: Any]
        }
        let app: [String: Any] = ["version": info?["CFBundleShortVersionString"] ?? "", "build": info?["CFBundleVersion"] ?? ""]
        let system = await MainActor.run { UIDevice.current.systemVersion }
        let device: [String: Any] = ["model": model, "system": system]
        let videoInfo: [String: Any] = ["file": video.lastPathComponent, "width": size.width, "height": size.height,
                                        "nominal_fps": nominal, "timescale": timescale, "frames": series.count, "measured_fps": series.fps]
        let regionInfo: [String: Any] = ["source": rect(regions.source), "goggles": rect(regions.display),
                                         "units": "fractions of the decoded frame, origin top left"]
        let analysis: [String: Any] = ["source_delta": report.sourceDelta, "goggles_delta": report.displayDelta,
                                       "max_latency_s": report.maxLatency, "unmatched_source": report.unmatchedSource]
        let summaries: [String: Any] = ["first_ms": summary(report.first), "average_ms": summary(report.average), "full_ms": summary(report.full)]
        let pairs: [[String: Any]] = report.pairs.map { p in
            ["source": edge(p.source), "goggles": edge(p.display), "first_ms": p.firstMs, "average_ms": p.averageMs, "full_ms": p.fullMs]
        }
        let frames: [String: Any] = ["time_s": series.times, "time_regularized_s": report.times,
                                     "source_luma": series.source, "goggles_luma": series.display]
        var object: [String: Any] = [:]
        object["app"] = app
        object["device"] = device
        object["video"] = videoInfo
        object["regions"] = regionInfo
        object["analysis"] = analysis
        object["summary"] = summaries
        object["pairs"] = pairs
        object["source_edges"] = report.sourceEdges.map(edge)
        object["goggles_edges"] = report.displayEdges.map(edge)
        object["frames"] = frames
        object["camera"] = Recordings.camera(for: video).map { ["exposure_s": $0.exposure, "iso": $0.iso] as [String: Any] } ?? NSNull()
        object["headline"] = ["first_light_ms": summary(report.headline.summary), "polarity": report.headline.polarity?.rawValue ?? "both"] as [String: Any]
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    }
}
