import AVFoundation
import LatencyCore
import SwiftUI

/// One recording: draw the source and goggle regions on a frame, check their brightness swings, then measure.
struct RegionsView: View {
    let url: URL
    var onMeasured: () -> Void
    @State private var image: CGImage?
    @State private var regions = Regions()
    @State private var editing: Region = .source
    @State private var levels: (source: ClosedRange<Double>, display: ClosedRange<Double>)?
    @State private var progress: Double?
    @State private var error: String?

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Group {
                if let image { RegionPicker(image: image, regions: $regions, editing: $editing) }
                else { RoundedRectangle(cornerRadius: 18).fill(Color.black).overlay(ProgressView().tint(.white)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls.frame(width: 250)
        }
        .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 16)
        .background(Theme.screen)
        .navigationTitle(Recordings.title(url))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: url) }
        .task { await load() }
        .task(id: regions) { await peek() }
        .onChange(of: regions) { _, r in Recordings.save(r, for: url) }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Region", selection: $editing) {
                ForEach(Region.allCases) { r in
                    Label { Text(r.title) } icon: { Image(systemName: "square.fill").foregroundStyle(r.color) }.tag(r)
                }
            }
            .pickerStyle(.segmented)
            Text(editing == .source ? "Tap the middle of the flashing screen." : "Tap the middle of one goggle screen, away from its edges.")
                .font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                MonoLabel("Brightness")
                level(.source, levels?.source)
                level(.display, levels?.display)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 14)
            if let l = levels, [l.source, l.display].contains(where: { $0.upperBound >= 250 || $0.lowerBound <= 3 }) {
                Text("Overexposed: the video hits pure white (or black) there, which hides the start of a change. Next time, tap the goggles on the camera screen to meter on them.")
                    .font(.caption).foregroundStyle(Theme.warningText).fixedSize(horizontal: false, vertical: true)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            Spacer(minLength: 0)
            if let progress {
                ProgressView(value: progress) { Text("Reading frames…").font(.caption) }
            } else {
                Button("Measure") { Task { await measure() } }
                    .buttonStyle(PrimaryCapsule())
                    .disabled(!regions.complete)
                    .opacity(regions.complete ? 1 : 0.4)
            }
        }
    }

    private func level(_ r: Region, _ range: ClosedRange<Double>?) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(r.color).frame(width: 8, height: 8)
            Text(r.title)
            Spacer()
            Text(range.map { "\(Int($0.lowerBound)) – \(Int($0.upperBound))" } ?? (regions[r] == nil ? "Not placed" : "…"))
                .fontWeight(.semibold).monospacedDigit()
                .foregroundStyle(range.map { $0.upperBound >= 250 || $0.lowerBound <= 3 } == true ? Theme.warningText : .primary)
        }
        .font(.footnote)
    }

    private func load() async {
        if let r = Recordings.regions(for: url) { regions = r }
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = false  // the frames as the reader decodes them
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .positiveInfinity
        do { image = try await gen.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image }
        catch { self.error = error.localizedDescription }
    }

    /// The first two seconds' brightness range in each region: a region off the flash shows a flat range.
    private func peek() async {
        guard let s = regions.source ?? regions.display, let d = regions.display ?? regions.source else { levels = nil; return }
        try? await Task.sleep(for: .milliseconds(250))  // let a drag finish
        guard !Task.isCancelled, let series = try? await BrightnessReader.read(url: url, source: s, display: d, limit: 2),
              !Task.isCancelled, let smin = series.source.min(), let smax = series.source.max(),
              let dmin = series.display.min(), let dmax = series.display.max() else { return }
        levels = (smin...smax, dmin...dmax)
    }

    private func measure() async {
        guard let s = regions.source, let d = regions.display else { return }
        if Recordings.series(for: url, regions: regions) != nil { onMeasured(); return }  // already read with these regions
        error = nil; progress = 0
        defer { progress = nil }
        do {
            let url = url, regions = regions
            let series = try await Task.detached(priority: .userInitiated) {
                try await BrightnessReader.read(url: url, source: s, display: d) { p in
                    Task { @MainActor in if progress != nil { progress = p } }
                }
            }.value
            Recordings.save(series, regions: regions, for: url)
            onMeasured()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
