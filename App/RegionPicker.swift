import SwiftUI

enum Region: String, CaseIterable, Identifiable, Codable {
    case source, display
    var id: Self { self }
    var title: String { self == .source ? "Source" : "Goggles" }
    var color: Color { self == .source ? Theme.source : Theme.goggles }
}

/// Regions in fractions of the frame (0…1, origin top left), saved beside the recording.
struct Regions: Codable, Equatable {
    var source: CGRect?
    var display: CGRect?
    subscript(r: Region) -> CGRect? {
        get { r == .source ? source : display }
        set { if r == .source { source = newValue } else { display = newValue } }
    }
    var complete: Bool { source != nil && display != nil }
}

/// A frame of the recording. Tapping (or dragging) places the selected region's small square under the finger; after
/// the source is placed, the goggles are next.
struct RegionPicker: View {
    let image: CGImage
    @Binding var regions: Regions
    @Binding var editing: Region
    /// The square's side, as a fraction of the frame's height: small enough to sit inside one goggle screen.
    static let side: CGFloat = 0.07

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1).resizable().frame(width: size.width, height: size.height)
                ForEach(Region.allCases) { r in
                    if let rect = regions[r] {
                        let f = CGRect(x: rect.minX * size.width, y: rect.minY * size.height,
                                       width: rect.width * size.width, height: rect.height * size.height)
                        Rectangle().fill(r.color.opacity(0.25))
                            .overlay(Rectangle().strokeBorder(r.color, lineWidth: r == editing ? 3 : 2))
                            .frame(width: f.width, height: f.height)
                            .offset(x: f.minX, y: f.minY)
                        Text(r.title.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(0.6)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(r.color).foregroundStyle(.black)
                            .fixedSize()
                            .offset(x: f.minX, y: f.minY < 20 ? f.maxY + 2 : f.minY - 18)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Tag(text: "Tap to place \(editing.title)", fill: .black.opacity(0.55), ink: .white).padding(10)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in place(at: g.location, in: size) }
                .onEnded { g in
                    place(at: g.location, in: size)
                    if editing == .source { editing = .display }  // the goggles are next
                })
        }
        .aspectRatio(CGFloat(image.width) / CGFloat(image.height), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// A square (in pixels) centred on `p`, kept inside the frame.
    private func place(at p: CGPoint, in size: CGSize) {
        let h = Self.side, w = Self.side * CGFloat(image.height) / CGFloat(image.width)
        let x = min(max(p.x / size.width - w / 2, 0), 1 - w), y = min(max(p.y / size.height - h / 2, 0), 1 - h)
        regions[editing] = CGRect(x: x, y: y, width: w, height: h)
    }
}
