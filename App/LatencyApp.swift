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

enum HomeTab { case guide, recordings }

/// What it is and the actions on the left; on the right, the guide (first run) or the recordings.
struct HomeView: View {
    @State private var path: [Route] = []
    @State private var recordings: [(url: URL, summary: RecordingSummary)] = []
    @State private var capturing = false
    @State private var flashing = false
    @State private var about = false
    @State private var tab: HomeTab = .guide
    @State private var shownOnce = false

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
            CaptureView { url in reload(); tab = .recordings; path = [.regions(url)] }
        }
        .fullScreenCover(isPresented: $flashing) { FlasherView() }
        .sheet(isPresented: $about) { AboutSheet() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                MonoLabel("FPV Latency")
                Spacer()
                Button { about = true } label: { Image(systemName: "info.circle").font(.system(size: 18)).frame(width: 44, height: 28) }
                    .accessibilityLabel("About and credits")
            }
            Text("How late are your goggles?").font(.system(size: 28, weight: .bold)).tracking(-0.3)
                .fixedSize(horizontal: false, vertical: true).minimumScaleFactor(0.8)
            Text("Glass-to-glass latency, measured with your iPhone's camera at 240 fps.")
                .font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button { about = true } label: {
                Text("Method: Joshua Bardwell's fpv-latency-tool").font(.caption).foregroundStyle(.secondary).underline()
            }
            .buttonStyle(.plain)
            Spacer(minLength: 8)
            Button { capturing = true } label: {
                HStack(spacing: 8) {
                    ZStack { Circle().stroke(Color(.systemBackground), lineWidth: 1.6).frame(width: 17, height: 17); Circle().fill(.red).frame(width: 8, height: 8) }
                    Text("Record a test")
                }
            }
            .buttonStyle(PrimaryCapsule())
            ShareLink(item: Theme.flasherURL, subject: Text("FPV Latency flasher"),
                      message: Text("Open this on the screen the FPV camera films: it flashes black and white for FPV Latency.")) {
                Label("Send the flasher to my computer", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(SecondaryCapsule())
            Button { flashing = true } label: {
                Text("or flash this phone's screen").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).frame(height: 32)
            }
            .buttonStyle(.plain)
            .padding(.bottom, -6)
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Show", selection: $tab) {
                    Text("Guide").tag(HomeTab.guide)
                    Text(recordings.isEmpty ? "Recordings" : "Recordings · \(recordings.count)").tag(HomeTab.recordings)
                }
                .pickerStyle(.segmented).fixedSize()
                Spacer()
                if tab == .recordings && !recordings.isEmpty {
                    Text("Average latency").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 10)
            if tab == .guide {
                GuideView().padding(.horizontal, 14)
                Spacer(minLength: 0)
            } else if recordings.isEmpty {
                Text("No recordings yet. Record a test, or follow the guide first.").font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(24)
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
        .padding(.top, 14)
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

    private func reload() {
        recordings = Recordings.all().map { ($0, Recordings.summary($0)) }
        if !shownOnce { tab = recordings.isEmpty ? .guide : .recordings; shownOnce = true }  // the guide on first run
    }
}
