import AVFoundation
import Observation
import UIKit

/// The back camera at its highest frame rate, exposure, focus and white balance locked, recording to a movie file.
/// The app runs in landscape (home side on the right), which is the sensor's own orientation: the file is recorded
/// with no rotation, so the regions picked on its frames match what the preview showed.
@Observable
final class CameraController: NSObject, AVCaptureFileOutputRecordingDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera")
    private let movie = AVCaptureMovieFileOutput()
    private var device: AVCaptureDevice?
    private var relockWork: DispatchWorkItem?
    private var exposure: (duration: Double, iso: Double)?

    // what the screen shows (main thread)
    var formatText = ""
    var fps = 0
    var locked = false
    var exposureText = ""
    var recording = false
    var recordingStart: Date?
    var error: String?
    var finished: URL?

    func start() {
        queue.async { [self] in
            if session.inputs.isEmpty { configure() }
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { report(error: "No back camera."); return }
        self.device = device
        session.beginConfiguration()
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(movie) { session.addOutput(movie) }
        applyFastestFormat(device)  // after adding the input: it sets the session preset to inputPriority
        if let c = movie.connection(with: .video) {
            if c.isVideoRotationAngleSupported(0) { c.videoRotationAngle = 0 }
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }  // it warps and delays frames
        }
        session.commitConfiguration()
        meterThenLock(at: CGPoint(x: 0.5, y: 0.5))
    }

    /// The format with the highest frame rate; among those, the largest up to 1080p (4K costs decoding time for nothing).
    private func applyFastestFormat(_ device: AVCaptureDevice) {
        func score(_ f: AVCaptureDevice.Format) -> (Double, Int, Int) {
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let area = Int(d.width) * Int(d.height)
            let fps = f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
            return (fps, area <= 1920 * 1080 ? 1 : 0, area <= 1920 * 1080 ? area : -area)
        }
        guard let best = device.formats.max(by: { score($0) < score($1) }), (try? device.lockForConfiguration()) != nil else { return }
        let fps = best.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        device.activeFormat = best
        let frame = CMTime(value: 1, timescale: CMTimeScale(fps.rounded()))
        device.activeVideoMinFrameDuration = frame
        device.activeVideoMaxFrameDuration = frame
        // anything that changes the brightness on its own would fake transitions
        if best.isVideoHDRSupported { device.automaticallyAdjustsVideoHDREnabled = false; device.isVideoHDREnabled = false }
        if device.isLowLightBoostSupported { device.automaticallyEnablesLowLightBoostWhenAvailable = false }
        device.unlockForConfiguration()
        let d = CMVideoFormatDescriptionGetDimensions(best.formatDescription)
        DispatchQueue.main.async { self.fps = Int(fps.rounded()); self.formatText = "\(d.width)×\(d.height) @ \(Int(fps.rounded())) fps" }
    }

    /// Lets auto exposure and focus settle on `point` (0…1 in the sensor's frame), then locks everything.
    func meterThenLock(at point: CGPoint) {
        queue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            relockWork?.cancel()
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = point }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { device.whiteBalanceMode = .continuousAutoWhiteBalance }
            device.unlockForConfiguration()
            DispatchQueue.main.async { self.locked = false; self.exposureText = "" }
            let work = DispatchWorkItem { [weak self] in self?.lock() }
            relockWork = work
            queue.asyncAfter(deadline: .now() + 1.5, execute: work)
        }
    }

    /// Pins exposure (no longer than one frame), ISO, focus and white balance at their current values.
    private func lock() {
        guard let device, (try? device.lockForConfiguration()) != nil else { return }
        let f = device.activeFormat
        // Expose for the whole frame, at the brightness auto exposure chose (ISO traded for time): no moment of a
        // change falls between two frames, and a frame part-way through a change says how far in it began, which
        // places first light within the frame. Too bright even at the lowest ISO: the shorter time that fits.
        let metered = device.exposureDuration.seconds * Double(device.iso)
        let frame = device.activeVideoMinFrameDuration
        var duration = min(frame, f.maxExposureDuration)
        var iso = Float(metered / duration.seconds)
        if iso < f.minISO {
            iso = f.minISO
            duration = max(f.minExposureDuration, CMTime(seconds: metered / Double(f.minISO), preferredTimescale: 1_000_000))
        }
        iso = min(iso, f.maxISO)
        if device.isExposureModeSupported(.custom) {
            device.setExposureModeCustom(duration: duration, iso: iso, completionHandler: nil)
        } else if device.isExposureModeSupported(.locked) {
            device.exposureMode = .locked
        }
        if device.isFocusModeSupported(.locked) { device.focusMode = .locked }
        if device.isWhiteBalanceModeSupported(.locked) { device.whiteBalanceMode = .locked }
        device.unlockForConfiguration()
        let text = "1/\(Int((1 / duration.seconds).rounded())) s · ISO \(Int(iso))"
        exposure = (duration.seconds, Double(iso))
        DispatchQueue.main.async { self.locked = true; self.exposureText = text }
    }

    func toggleRecording() {
        queue.async { [self] in
            if movie.isRecording { movie.stopRecording(); return }
            relockWork?.perform()  // never record while still metering
            let url = Recordings.newURL()
            if let e = exposure { Recordings.save(CameraInfo(exposure: e.duration, iso: e.iso), for: url) }
            movie.startRecording(to: url, recordingDelegate: self)
            DispatchQueue.main.async { self.recording = true; self.recordingStart = Date() }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection], error: Error?) {
        let ok = error == nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false)
        DispatchQueue.main.async {
            self.recording = false; self.recordingStart = nil
            if ok { self.finished = url } else { self.error = error?.localizedDescription }
        }
    }

    private func report(error: String) { DispatchQueue.main.async { self.error = error } }
}
