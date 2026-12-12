import Charts
import LatencyCore
import SwiftUI

/// One flash, close up: both regions' brightness frame by frame (each step is one frame), in milliseconds from the
/// source's first light, with the goggles' first light and full frame marked.
struct FlashCloseUp: View {
    let series: BrightnessSeries
    let times: [Double]
    /// The source's first light, within its frame: the chart's zero.
    let onset: Double
    let pair: LatencyPair
    let index: Int
    let count: Int
    @Binding var selected: Int

    var body: some View {
        let lo = max(0, pair.source.first - 6), hi = min(series.count - 1, max(pair.display.full, pair.display.anchor) + 14)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Flash \(index + 1) of \(count) · \(pair.polarity == .rising ? "on" : "off")").font(.headline)
                Spacer()
                Button { selected = index - 1 } label: { Image(systemName: "chevron.left") }
                    .disabled(index == 0).accessibilityLabel("Previous flash")
                Button { selected = index + 1 } label: { Image(systemName: "chevron.right") }
                    .disabled(index == count - 1).accessibilityLabel("Next flash")
            }
            .buttonStyle(StepButton())
            Chart {
                RectangleMark(xStart: .value("ms", 0), xEnd: .value("ms", pair.firstMs), yStart: .value("y", 1.38), yEnd: .value("y", 1.5))
                    .foregroundStyle(Theme.fill)
                    .annotation(position: .overlay) { bar("First light \(Theme.ms(pair.firstMs)) ms") }
                RectangleMark(xStart: .value("ms", 0), xEnd: .value("ms", max(pair.fullMs, pair.firstMs + 0.5)), yStart: .value("y", 1.22), yEnd: .value("y", 1.34))
                    .foregroundStyle(Theme.fill)
                    .annotation(position: .overlay) { bar("Full frame \(Theme.ms(pair.fullMs)) ms") }
                RuleMark(x: .value("ms", 0)).foregroundStyle(Theme.source).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                RuleMark(x: .value("ms", pair.firstMs)).foregroundStyle(Theme.goggles).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                RuleMark(x: .value("ms", pair.fullMs)).foregroundStyle(Theme.goggles)
                ForEach(lo...hi, id: \.self) { i in
                    LineMark(x: .value("ms", ms(i)), y: .value("Level", norm(series.source[i], series.source[lo...hi])), series: .value("Region", "Source"))
                        .foregroundStyle(Theme.source).interpolationMethod(.stepEnd).lineStyle(StrokeStyle(lineWidth: 2.5))
                    LineMark(x: .value("ms", ms(i)), y: .value("Level", norm(series.display[i], series.display[lo...hi])), series: .value("Region", "Goggles"))
                        .foregroundStyle(Theme.goggles).interpolationMethod(.stepEnd).lineStyle(StrokeStyle(lineWidth: 2.5))
                }
            }
            .chartXScale(domain: ms(lo)...ms(hi))
            .chartYScale(domain: -0.1...1.55)
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel().font(.caption2) } }
            .chartXAxisLabel(position: .bottom, alignment: .trailing) {
                Text("ms after the source's first light · one step = one frame").font(.caption2)
            }
            .frame(height: 220)
            .clipped()
            HStack(spacing: 16) {
                legend("Source", Theme.source)
                legend("Goggles", Theme.goggles)
            }
            .font(.footnote)
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 12)
        .card()
    }

    private func ms(_ i: Int) -> Double { (times[i] - onset) * 1000 }
    /// Each line scaled to its own range in the window shown (0 darkest, 1 brightest), clamped: the edge's measured
    /// levels can sit inside a slow ramp, and a line must never leave the chart.
    private func norm(_ v: Double, _ window: ArraySlice<Double>) -> Double {
        guard let lo = window.min(), let hi = window.max(), hi > lo else { return 0 }
        return min(1, max(0, (v - lo) / (hi - lo)))
    }
    private func bar(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .semibold, design: .monospaced)).lineLimit(1).fixedSize()
    }
    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 6) { Capsule().fill(color).frame(width: 14, height: 3); Text(name) }
    }
}

/// Every flash's average, stacked per value (the values fall on whole frames), with the median dashed.
struct FlashSpread: View {
    let report: LatencyReport

    private struct Dot: Identifiable { let id: Int; let ms: Double; let stack: Int; let on: Bool }

    var body: some View {
        var seen: [Int: Int] = [:]
        let dots = report.pairs.enumerated().map { n, p -> Dot in
            let key = Int((p.averageMs * 10).rounded())
            seen[key, default: 0] += 1
            return Dot(id: n, ms: p.averageMs, stack: seen[key]!, on: p.polarity == .rising)
        }
        let top = max(4, dots.map(\.stack).max() ?? 1)
        let xs = dots.map(\.ms), pad = max(1, report.frameMs)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                MonoLabel("Every flash, average")
                Spacer()
                Text("Filled on, hollow off · dashed line: median · values fall on whole frames").font(.caption).foregroundStyle(.secondary)
            }
            Chart {
                if let m = report.average?.median {
                    RuleMark(x: .value("ms", m)).foregroundStyle(.primary).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                ForEach(dots) { d in
                    PointMark(x: .value("ms", d.ms), y: .value("n", d.stack))
                        .symbol { Circle().fill(d.on ? Color.primary : Theme.card).overlay(Circle().stroke(Color.primary, lineWidth: 2)).frame(width: 12, height: 12) }
                }
            }
            .chartXScale(domain: (xs.min()! - pad)...(xs.max()! + pad))
            .chartYScale(domain: 0.3...(Double(top) + 0.7))
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { v in AxisValueLabel { if let x = v.as(Double.self) { Text("\(Theme.ms(x)) ms") } }.font(.caption2) } }
            .frame(height: CGFloat(top) * 14 + 30)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .card()
    }
}

private struct StepButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .bold))
            .frame(width: 44, height: 32)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(enabled ? Color.primary : Color(.tertiaryLabel))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
