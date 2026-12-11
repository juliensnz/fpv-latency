import SwiftUI

/// Credits: the method is Joshua Bardwell's fpv-latency-tool, reimplemented here; the app's own source and licence.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    static let bardwellRepo = URL(string: "https://github.com/joshuabardwell/fpv-latency-tool")!
    static let sourceRepo = URL(string: "https://github.com/juliensnz/fpv-latency")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        MonoLabel("Original method")
                        Text("Joshua Bardwell's fpv-latency-tool").font(.headline)
                        Text("The way this app measures latency comes from Joshua Bardwell's desktop tool: film a hard flash and the goggles together, find each transition, then time it from the source's first light to the goggles' first light and full frame. FPV Latency reimplements that method on the iPhone and adds the capture. Thank you, Joshua.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Link(destination: Self.bardwellRepo) {
                            Label("See the original tool on GitHub", systemImage: "arrow.up.right.square")
                        }
                        .buttonStyle(SecondaryCapsule())
                        .padding(.top, 4)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading).card()

                    VStack(alignment: .leading, spacing: 8) {
                        MonoLabel("This app")
                        Text("Open source, under the GNU AGPL v3. From the makers of OverLap, the FPV lap timer. It collects nothing: recordings stay on this phone.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Link(destination: Self.sourceRepo) { Label("Source code", systemImage: "chevron.left.forwardslash.chevron.right") }
                            Link(destination: Theme.flasherURL) { Label("Web flasher", systemImage: "rectangle.lefthalf.filled") }
                        }
                        .buttonStyle(SecondaryCapsule())
                        .padding(.top, 4)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading).card()
                }
                .padding(.horizontal, 4).padding(.vertical, 8)
            }
            .background(Theme.screen)
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
