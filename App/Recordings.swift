import Foundation
import LatencyCore

/// The recordings, in Documents/Recordings (visible in the Files app and Finder). Beside each video: the regions last
/// drawn on it, and the brightness read with them, so a measured recording reopens on its results at once.
enum Recordings {
    static var folder: URL {
        let url = URL.documentsDirectory.appending(path: "Recordings", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func newURL() -> URL {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return folder.appending(path: "Latency \(f.string(from: Date())).mov")
    }

    static func all() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { ["mov", "mp4", "m4v"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// "Dec 12, 14:32" from the file name the app gives, else the name itself.
    static func title(_ url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        let f = DateFormatter()
        f.dateFormat = "'Latency' yyyy-MM-dd HH-mm-ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        guard let date = f.date(from: name) else { return name }
        return date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    static func regionsURL(for video: URL) -> URL { video.appendingPathExtension("regions.json") }
    static func seriesURL(for video: URL) -> URL { video.appendingPathExtension("series.json") }

    static func regions(for video: URL) -> Regions? {
        (try? Data(contentsOf: regionsURL(for: video))).flatMap { try? JSONDecoder().decode(Regions.self, from: $0) }
    }

    static func save(_ regions: Regions, for video: URL) {
        if let data = try? JSONEncoder().encode(regions) { try? data.write(to: regionsURL(for: video)) }
    }

    /// The brightness read with `regions`; nil once the regions changed.
    static func series(for video: URL, regions: Regions) -> BrightnessSeries? {
        guard let data = try? Data(contentsOf: seriesURL(for: video)),
              let cached = try? JSONDecoder().decode(CachedSeries.self, from: data), cached.regions == regions else { return nil }
        return cached.series
    }

    static func save(_ series: BrightnessSeries, regions: Regions, for video: URL) {
        if let data = try? JSONEncoder().encode(CachedSeries(regions: regions, series: series)) {
            try? data.write(to: seriesURL(for: video))
        }
    }

    static func delete(_ video: URL) {
        for url in [video, regionsURL(for: video), seriesURL(for: video)] { try? FileManager.default.removeItem(at: url) }
    }

    /// What the home list shows for a recording.
    static func summary(_ video: URL) -> RecordingSummary {
        guard let regions = regions(for: video), let series = series(for: video, regions: regions) else { return .init(measured: nil) }
        return .init(measured: LatencyAnalyzer.analyze(series))
    }

    private struct CachedSeries: Codable {
        var regions: Regions
        var series: BrightnessSeries
    }
}

struct RecordingSummary {
    let measured: LatencyReport?
    var detail: String {
        guard let r = measured else { return "Not measured yet" }
        var parts = ["\(Int(r.fps.rounded())) fps", "\(r.pairs.count) flashes"]
        if r.flaggedPairs > 0 { parts.append("\(r.flaggedPairs) flagged") }
        return parts.joined(separator: " · ")
    }
    var average: String { measured?.average.map { "\(Theme.ms($0.mean)) ms" } ?? "—" }
    var flagged: Bool { (measured?.flaggedPairs ?? 0) > 0 }
}
