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

/// A frame of the recording; dragging draws the selected region's rectangle on it.
struct RegionPicker: View {
    let image: CGImage
    @Binding var regions: Regions
    let editing: Region

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1).resizable().frame(width: size.width, height: size.height)
                ForEach(Region.allCases) { r in
                    if let rect = regions[r] {
                        let f = CGRect(x: rect.minX * size.width, y: rect.minY * size.height,
                                       width: rect.width * size.width, height: rect.height * size.height)
                        Rectangle().fill(r.color.opacity(0.18))
                            .overlay(Rectangle().strokeBorder(r.color, lineWidth: r == editing ? 3 : 2))
                            .frame(width: f.width, height: f.height)
                            .offset(x: f.minX, y: f.minY)
                        Text(r.title.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(0.6)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(r.color).foregroundStyle(.black)
                            .offset(x: f.minX, y: max(0, f.minY - 18))
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Tag(text: "Drag to redraw", fill: .black.opacity(0.55), ink: .white).padding(10)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4).onChanged { g in
                let a = g.startLocation, b = g.location
                let r = CGRect(x: min(a.x, b.x) / size.width, y: min(a.y, b.y) / size.height,
                               width: abs(b.x - a.x) / size.width, height: abs(b.y - a.y) / size.height)
                regions[editing] = r.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            })
        }
        .aspectRatio(CGFloat(image.width) / CGFloat(image.height), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
