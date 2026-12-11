import SwiftUI

/// The OverLap Design System's values, as this app uses them: system grouped surfaces, `label` as the only button
/// colour, colour spent on meaning (the two regions, success, danger, warning), monospaced digits everywhere.
enum Theme {
    static let source = Color(red: 0x3d / 255, green: 0x96 / 255, blue: 0xea / 255)   // pilot-1
    static let goggles = Color(red: 0xdb / 255, green: 0x95 / 255, blue: 0x0b / 255)  // pilot-5
    static let warningText = Color(red: 0x99 / 255, green: 0x52 / 255, blue: 0x00 / 255)  // health-watch-text
    static let warningFill = Color.orange.opacity(0.16)
    static let fill = Color(.tertiarySystemFill)
    static let screen = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let separator = Color(.separator)
    /// The page that runs the flasher in any browser: send it to the phone or tablet used as the source.
    static let flasherURL = URL(string: "https://juliensnz.github.io/fpv-latency/")!

    static func ms(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) }
}

/// THIS WEEK-style kicker: SF Mono, uppercase, tracked.
struct MonoLabel: View {
    let text: String
    var color: Color = .secondary
    init(_ text: String, color: Color = .secondary) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(1.6).foregroundStyle(color)
    }
}

/// RACE-style tag.
struct Tag: View {
    let text: String
    var fill: Color = Theme.fill
    var ink: Color = .primary
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(0.6)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(fill, in: RoundedRectangle(cornerRadius: 5)).foregroundStyle(ink)
    }
}

/// The one main action of a screen: a full-width capsule in `label` with inverse text.
struct PrimaryCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(Color.primary, in: Capsule()).foregroundStyle(Color(.systemBackground))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A quiet secondary action on `screen` or `card`.
struct SecondaryCapsule: ButtonStyle {
    var height: CGFloat = 44
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity).frame(height: height)
            .background(Theme.fill, in: Capsule()).foregroundStyle(.primary)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension View {
    /// A `card` surface with the large-card radius.
    func card(radius: CGFloat = 24) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// A circular 44 pt button on a camera picture.
struct CameraCircle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            .frame(width: 44, height: 44).background(.black.opacity(0.55), in: Circle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A pill of state on a camera picture.
struct CameraPill<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 6) { content }
            .font(.system(size: 13, weight: .semibold)).monospacedDigit()
            .padding(.horizontal, 12).frame(height: 32)
            .background(.black.opacity(0.55), in: Capsule())
    }
}
