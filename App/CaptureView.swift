import SwiftUI

/// Full-screen camera, always dark: frame the flashing source on the left and the goggles on the right (not stacked:
/// the sensor reads rows top to bottom), then record ten flashes or more.
struct CaptureView: View {
    @State private var camera = CameraController()
    @Environment(\.dismiss) private var dismiss
    var onRecorded: (URL) -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            HStack(spacing: 0) {
                ZStack {
                    // the picture is centred left of the rail, so the guide's middle is the picture's
                    CameraPreview(session: camera.session) { camera.meterThenLock(at: $0) }
                        .ignoresSafeArea(edges: [.vertical, .leading])
                    guide.ignoresSafeArea(edges: [.vertical, .leading])
                    overlay.padding(.vertical, 16).padding(.trailing, 12)
                }
                rail
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { camera.start(); UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { camera.stop(); UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: camera.finished) { _, url in
            guard let url else { return }
            camera.stop()
            dismiss()
            onRecorded(url)
        }
        .alert("Camera", isPresented: .constant(camera.error != nil)) {
            Button("OK") { camera.error = nil }
        } message: { Text(camera.error ?? "") }
    }

    /// The dashed middle line: the source goes left of it, the goggles right.
    private var guide: some View {
        GeometryReader { geo in
            let x = geo.size.width / 2
            Path { p in p.move(to: CGPoint(x: x, y: 64)); p.addLine(to: CGPoint(x: x, y: geo.size.height - 64)) }
                .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            MonoLabel("Source", color: .white.opacity(0.7)).fixedSize()
                .position(x: x - 40, y: 70)
            MonoLabel("Goggles", color: .white.opacity(0.7)).fixedSize()
                .position(x: x + 44, y: 70)
        }
        .allowsHitTesting(false)
    }

    private var overlay: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 8) {
                Button { camera.stop(); dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(CameraCircle())
                    .accessibilityLabel("Close")
                    .disabled(camera.recording)
                CameraPill {
                    Image(systemName: "camera")
                    Text(camera.formatText.isEmpty ? "…" : camera.formatText)
                }
                CameraPill {
                    Image(systemName: camera.locked ? "lock.fill" : "lock.open")
                    Text(camera.locked ? "Locked · \(camera.exposureText) · focus" : "Metering…")
                }
                .foregroundStyle(camera.locked ? Color.green : Color.yellow)
                if camera.fps > 0 && camera.fps < 120 {
                    CameraPill { Image(systemName: "exclamationmark.triangle"); Text("Below 120 fps") }.foregroundStyle(.orange)
                }
            }
            Spacer()
            Text("Source on the left, goggles on the right. Tap the picture to meter again.")
                .font(.footnote).foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .frame(maxWidth: 300, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rail: some View {
        VStack(spacing: 14) {
            Spacer()
            if let start = camera.recordingStart {
                TimelineView(.periodic(from: start, by: 0.5)) { ctx in
                    HStack(spacing: 6) {
                        Circle().fill(.white).frame(width: 7, height: 7)
                        Text(Duration.seconds(ctx.date.timeIntervalSince(start)).formatted(.time(pattern: .minuteSecond)))
                    }
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 10).frame(height: 26)
                    .background(Color.red, in: Capsule())
                }
            }
            Button { camera.toggleRecording() } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 76, height: 76)
                    RoundedRectangle(cornerRadius: camera.recording ? 6 : 30)
                        .fill(.red).frame(width: camera.recording ? 28 : 60, height: camera.recording ? 28 : 60)
                }
                .animation(.easeInOut(duration: 0.15), value: camera.recording)
            }
            .accessibilityLabel(camera.recording ? "Stop recording" : "Record")
            .disabled(!camera.locked && !camera.recording)
            .opacity(!camera.locked && !camera.recording ? 0.5 : 1)
            Text(camera.recording ? "10+ flashes" : " ").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
            Spacer()
        }
        .frame(width: 120)
        .frame(maxHeight: .infinity)
        .background(.black.opacity(0.45))
        .ignoresSafeArea(edges: [.vertical, .trailing])
    }
}
