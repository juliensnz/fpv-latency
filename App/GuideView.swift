import SwiftUI

/// The setup, in four steps: what the Home screen shows on first run (and under Guide).
struct GuideView: View {
    private let steps: [(icon: String, title: String, text: String)] = [
        ("rectangle.lefthalf.filled", "Flash a screen",
         "Send the flasher to your computer, or use a monitor or an LED. Aim the FPV camera at it."),
        ("visionpro", "Goggles beside it",
         "Put the goggles near the flash, both facing your iPhone. Side by side, at the same height, is best."),
        ("record.circle", "Record 10+ flashes",
         "iPhone on a stand, in landscape. Wait for the lock, then record about 15 seconds."),
        ("viewfinder", "Frame and measure",
         "Tap the flash, then one goggle screen, to place a square on each. Then tap Measure."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { n, s in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("\(n + 1)").font(.system(size: 11, weight: .bold, design: .monospaced))
                                .frame(width: 20, height: 20).background(Color.primary, in: Circle())
                                .foregroundStyle(Color(.systemBackground))
                            Text(s.title).font(.system(size: 15, weight: .semibold))
                            Spacer(minLength: 0)
                            Image(systemName: s.icon).font(.system(size: 14)).foregroundStyle(.secondary)
                        }
                        Text(s.text).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Theme.screen, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Text("Dim room · full brightness · hands off while recording").font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }
}
