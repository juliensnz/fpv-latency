import SwiftUI

/// A hard-edged black/white flash for the screen the FPV camera films. By default a square patch on mid-grey: the
/// picture's average brightness barely changes, so a camera's auto exposure (which most whoop cameras can't turn off)
/// has nothing to chase. Full screen is one tap away. Tap the picture to change the period; brightness is held at full.
/// The same flasher runs in any browser (`Theme.flasherURL`).
struct FlasherView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var period = 1.0
    @State private var patch = true
    @State private var start = Date()
    @State private var savedBrightness: CGFloat = UIScreen.main.brightness

    var body: some View {
        TimelineView(.animation) { ctx in
            let phase = ctx.date.timeIntervalSince(start).truncatingRemainder(dividingBy: period)
            let flash = phase < period / 2 ? Color.white : Color.black
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height) * 0.6
                ZStack {
                    patch ? Color(white: 0.5) : flash
                    if patch { flash.frame(width: side, height: side) }
                }
            }
            .ignoresSafeArea()
            .transaction { $0.animation = nil }
        }
        .contentShape(Rectangle())
        .onTapGesture { period = period == 1 ? 0.5 : period == 0.5 ? 2 : 1; start = Date() }
        .overlay(alignment: .topLeading) {
            HStack(spacing: 10) {
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44).background(Theme.fill, in: Circle()) }
                    .accessibilityLabel("Close")
                ShareLink(item: Theme.flasherURL) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).background(Theme.fill, in: Circle()) }
                    .accessibilityLabel("Send the flasher to my computer")
                Button { patch.toggle() } label: {
                    Text(patch ? "Patch · switch to full screen" : "Full screen · switch to patch").font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12).frame(height: 44).background(Theme.fill, in: Capsule())
                }
                MonoLabel("Every \(period.formatted()) s · tap to change", color: Color(.systemGray))
            }
            .buttonStyle(.plain)
            .labelStyle(.iconOnly)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Color(.systemGray))
            .padding(.top, 16)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true; savedBrightness = UIScreen.main.brightness; UIScreen.main.brightness = 1 }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; UIScreen.main.brightness = savedBrightness }
    }
}
