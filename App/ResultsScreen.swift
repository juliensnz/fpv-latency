import LatencyCore
import SwiftUI

/// The figures (average, first light, full frame), one flash close up, the spread, and every flash.
struct ResultsScreen: View {
    let url: URL
    @State private var data: (series: BrightnessSeries, report: LatencyReport)?
    @State private var selected = 0
    @State private var regions = Regions()
    @State private var exportFiles: [URL] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let data {
                    if data.report.pairs.isEmpty { empty } else { content(data.series, data.report) }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 28)
        }
        .background(Theme.screen)
        .navigationTitle(Recordings.title(url))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if exportFiles.isEmpty { ShareLink(item: url) } else {
                ShareLink(items: exportFiles) { Label("Export video and data", systemImage: "square.and.arrow.up") }
            }
        }
        .task {
            guard let regions = Recordings.regions(for: url), let series = Recordings.series(for: url, regions: regions) else { return }
            let report = Recordings.analyze(series, for: url)
            self.regions = regions
            data = (series, report)
            exportFiles = await DebugExport.files(video: url, regions: regions, series: series, report: report)
        }
    }

    private var empty: some View {
        Label("No matching flashes found. Check the regions sit on the flashing areas, and that the flashes are hard black/white steps.",
              systemImage: "exclamationmark.triangle")
            .foregroundStyle(Theme.warningText).padding(18).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    @ViewBuilder private func content(_ series: BrightnessSeries, _ r: LatencyReport) -> some View {
        let i = min(selected, r.pairs.count - 1)
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                MonoLabel("Latency · first light")
                let h = r.headline
                (Text(Theme.ms(h.summary?.mean ?? 0)) + Text(" ms").font(.system(size: 22, weight: .bold)).tracking(0))
                    .font(.system(size: 44, weight: .bold)).tracking(-1).monospacedDigit()
                Text("± \(Theme.ms(h.summary?.stdError ?? 0)) ms · \(h.summary?.count ?? 0) flashes" +
                     (h.polarity == .rising ? " (on: the off ones start in pure white)" : h.polarity == .falling ? " (off: the on ones start in pure black)" : "") +
                     " · \(Int(r.fps.rounded())) fps")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .tile()
            figure("Full frame", r.full, caption: r.sourceSettleMs > 2 * r.frameMs ? "Includes your screen's \(Theme.ms(r.sourceSettleMs)) ms" : "Goggles fully changed")
            figure("Average", r.average, caption: "Of first light and full")
        }
        .fixedSize(horizontal: false, vertical: true)

        FlashCloseUp(series: series, times: r.times, onset: r.sourceOnset(r.pairs[i]), pair: r.pairs[i], index: i, count: r.pairs.count, selected: $selected)
        FlashSpread(report: r)
        flashList(r, selected: i)
        Text(footer(r)).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
    }

    private func figure(_ title: String, _ s: LatencySummary?, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            MonoLabel(title)
            (Text(Theme.ms(s?.mean ?? 0)) + Text(" ms").font(.system(size: 17, weight: .bold)))
                .font(.system(size: 28, weight: .bold)).monospacedDigit()
            Text("\(Theme.ms(s?.min ?? 0)) – \(Theme.ms(s?.max ?? 0)) ms").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
        .tile()
        .frame(width: 200)
    }

    private func flashList(_ r: LatencyReport, selected: Int) -> some View {
        let columns = [GridItem(.fixed(44), alignment: .leading), GridItem(.fixed(70), alignment: .leading),
                       GridItem(.flexible(), alignment: .leading), GridItem(.fixed(110), alignment: .trailing),
                       GridItem(.fixed(110), alignment: .trailing), GridItem(.fixed(110), alignment: .trailing)]
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("#").frame(width: 44, alignment: .leading)
                Spacer()
                Text("FIRST").frame(width: 110, alignment: .trailing)
                Text("AVERAGE").frame(width: 110, alignment: .trailing)
                Text("FULL").frame(width: 110, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.6).foregroundStyle(.secondary)
            .padding(.horizontal, 18).padding(.bottom, 8)
            ForEach(Array(r.pairs.enumerated()), id: \.offset) { n, p in
                Button { self.selected = n } label: {
                    LazyVGrid(columns: columns, spacing: 0) {
                        Text("\(n + 1)").foregroundStyle(.secondary)
                        p.polarity == .rising ? Tag(text: "On", fill: .primary, ink: Color(.systemBackground)) : Tag(text: "Off")
                        Text(flagText(p)).font(.footnote).foregroundStyle(Theme.warningText)
                        Text(Theme.ms(p.firstMs))
                        Text(Theme.ms(p.averageMs)).fontWeight(.semibold)
                        Text(Theme.ms(p.fullMs))
                    }
                    .font(.system(size: 15)).monospacedDigit()
                    .frame(height: 34).padding(.horizontal, 18)
                    .background(n == selected ? Theme.fill : .clear)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 12).padding(.bottom, 4)
        .card()
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func flagText(_ p: LatencyPair) -> String {
        let w = Set(p.source.warnings + p.display.warnings)
        if w.contains(.clipped) { return "Overexposed" }
        if w.contains(.glare) { return "Glare ignored" }
        if w.contains(.unsteadyLevel) { return "Level drifted" }
        if w.contains(.lowSNR) { return "Noisy" }
        if w.contains(.slowRamp) { return "Slow change" }
        if w.contains(.ambiguous) { return "Flickers" }
        if w.contains(.uncharacterized) { return "Too close" }
        return ""
    }

    private func footer(_ r: LatencyReport) -> String {
        var s = "Every figure starts at the source's first light, placed within its frame from how lit that frame was. "
        s += r.unmatchedSource == 0 ? "Every source flash found a match on the goggles." :
            "\(r.unmatchedSource) source flash\(r.unmatchedSource == 1 ? "" : "es") had no match on the goggles."
        let on = r.pairs(.rising).map(\.firstMs), off = r.pairs(.falling).map(\.firstMs)
        if let a = LatencySummaryMedian.of(on), let b = LatencySummaryMedian.of(off), abs(a - b) > 2 * r.frameMs {
            s += " First light: \(Theme.ms(a)) ms on \"on\" flashes, \(Theme.ms(b)) ms on \"off\" ones."
        }
        if r.clippedPairs > r.pairs.count / 3 {
            s += " The video is overexposed (pure white or black) on \(r.clippedPairs) flashes: a change that starts there stays hidden" +
                " until it leaves that limit, so those flashes read late. On the camera screen, tap the goggles to meter on them."
        }
        let glare = r.pairs.filter { $0.display.warnings.contains(.glare) }.count
        if glare > 0 {
            s += " On \(glare) flash\(glare == 1 ? "" : "es") the goggles brightened a little before their picture changed: the flash" +
                " reflecting on them. First light skips it; shield the goggles from the flashing screen to avoid it."
        }
        if r.sourceSettleMs > 2 * r.frameMs {
            s += " Your flashing screen itself takes \(Theme.ms(r.sourceSettleMs)) ms to fully change: the full-frame and average" +
                " figures include that, first light doesn't."
        }
        if let skew = skew(r) {
            s += " The goggles sit \(Int((skew.offset * 100).rounded()))% of the picture \(skew.lower ? "lower" : "higher") than the source:" +
                " the camera reads rows top to bottom, so each figure may be up to \(Theme.ms(skew.ms)) ms \(skew.lower ? "high" : "low")."
        }
        if r.flaggedPairs > 0 {
            s += r.flaggedPairs == 1 ? " One flash is flagged: check it on the chart." : " \(r.flaggedPairs) flashes are flagged: check them on the chart."
        }
        return s
    }
}

enum LatencySummaryMedian {
    static func of(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted(), n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }
}

extension ResultsScreen {
    /// Rolling shutter: rows further down are read later, by at most one frame top to bottom. Only reported when the
    /// two regions are more than a tenth of the picture apart vertically.
    func skew(_ r: LatencyReport) -> (offset: Double, lower: Bool, ms: Double)? {
        guard let s = regions.source, let d = regions.display else { return nil }
        let dy = Double(d.midY - s.midY)
        guard abs(dy) > 0.1 else { return nil }
        return (abs(dy), dy > 0, abs(dy) * r.frameMs)
    }
}

private extension View {
    func tile() -> some View {
        padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .card()
    }
}
