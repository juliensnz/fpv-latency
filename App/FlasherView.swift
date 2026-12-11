import SwiftUI

/// A hard-edged black/white flash for the screen the FPV camera films. Tap to change the period; the screen stays at
/// full brightness. The same flasher runs in any browser (`Theme.flasherURL`), for a phone without the app.
struct FlasherView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var period = 1.0
    @State private var start = Date()
    @State private var savedBrightness: CGFloat = UIScreen.main.brightness

    var body: some View {
        TimelineView(.animation) { ctx in
            let phase = ctx.date.timeIntervalSince(start).truncatingRemainder(dividingBy: period)
            (phase < period / 2 ? Color.white : Color.black)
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
                    .accessibilityLabel("Send the flasher link to another phone")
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
