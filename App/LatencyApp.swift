import SwiftUI

@main
struct LatencyApp: App {
    var body: some Scene {
        WindowGroup { HomeView().tint(.primary) }  // as OverLap: label is the accent
    }
}

enum Route: Hashable {
    case regions(URL)
    case results(URL)
}

/// The three steps and the two actions on the left, the recordings on the right.
struct HomeView: View {
    @State private var path: [Route] = []
    @State private var recordings: [(url: URL, summary: RecordingSummary)] = []
    @State private var capturing = false
    @State private var flashing = false
    @State private var about = false

    var body: some View {
        NavigationStack(path: $path) {
            HStack(alignment: .top, spacing: 20) {
                intro.frame(width: 300)
                list
            }
            .padding(.top, 22).padding(.bottom, 20).padding(.horizontal, 4)
            .background(Theme.screen)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .regions(let url): RegionsView(url: url) { path.append(.results(url)) }
                case .results(let url): ResultsScreen(url: url)
                }
            }
            .onAppear(perform: reload)
        }
        .fullScreenCover(isPresented: $capturing) {
            CaptureView { url in reload(); path = [.regions(url)] }
        }
        .fullScreenCover(isPresented: $flashing) { FlasherView() }
        .sheet(isPresented: $about) { AboutSheet() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                MonoLabel("FPV Latency")
                Spacer()
                Button { about = true } label: { Image(systemName: "info.circle").font(.system(size: 17)).frame(width: 44, height: 28) }
                    .accessibilityLabel("About and credits")
            }
            Text("How late are your goggles?").font(.system(size: 28, weight: .bold)).tracking(-0.3)
            VStack(alignment: .leading, spacing: 8) {
                step(1, "Point the FPV camera at a flashing screen.")
                step(2, "Film the flash and the goggles side by side.")
                step(3, "Frame both, then measure.")
            }
            Button { about = true } label: {
                Text("Method by Joshua Bardwell's fpv-latency-tool").font(.caption).foregroundStyle(.secondary).underline()
            }
            .buttonStyle(.plain)
            Spacer(minLength: 12)
            Button { capturing = true } label: {
                HStack(spacing: 8) {
                    ZStack { Circle().stroke(Color(.systemBackground), lineWidth: 1.6).frame(width: 17, height: 17); Circle().fill(.red).frame(width: 8, height: 8) }
                    Text("Record a test")
                }
            }
            .buttonStyle(PrimaryCapsule())
            HStack(spacing: 8) {
                Button { flashing = true } label: { Label("Flasher on this phone", systemImage: "rectangle.lefthalf.filled") }
                    .buttonStyle(SecondaryCapsule())
                ShareLink(item: Theme.flasherURL, subject: Text("FPV Latency flasher"),
                          message: Text("Open this on the screen the FPV camera films.")) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44).background(Theme.fill, in: Circle()).foregroundStyle(.primary)
                }
                .accessibilityLabel("Send the flasher link to another phone")
            }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.system(size: 12, weight: .bold, design: .monospaced)).frame(width: 14, alignment: .leading)
            Text(text).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                MonoLabel("Recordings")
                Spacer()
                Text("Average latency").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18).padding(.bottom, 8)
            if recordings.isEmpty {
                Text("Your tests show up here.").font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(recordings, id: \.url) { item in
                        Button { open(item.url, measured: item.summary.measured != nil) } label: { row(item.url, item.summary) }
                            .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))
                            .listRowBackground(Theme.card)
                    }
                    .onDelete { idx in idx.forEach { Recordings.delete(recordings[$0].url) }; reload() }
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
            }
        }
        .padding(.top, 16)
        .card()
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func row(_ url: URL, _ s: RecordingSummary) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Recordings.title(url)).font(.system(size: 16, weight: .semibold))
                Text(s.detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if s.flagged { Tag(text: "Check", fill: Theme.warningFill, ink: Theme.warningText) }
            Text(s.average).font(.system(size: 20, weight: .semibold)).monospacedDigit().frame(minWidth: 84, alignment: .trailing)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func open(_ url: URL, measured: Bool) {
        path = measured ? [.regions(url), .results(url)] : [.regions(url)]
    }

    private func reload() { recordings = Recordings.all().map { ($0, Recordings.summary($0)) } }
}
