import AVFoundation
import CoreGraphics
import CoreVideo

public enum BrightnessReaderError: Error, LocalizedError {
    case noVideoTrack, cannotRead(String)
    public var errorDescription: String? {
        switch self {
        case .noVideoTrack: "The file has no video track."
        case .cannotRead(let why): "Can't read the video: \(why)"
        }
    }
}

/// Reads the mean luma of two regions in every frame, in one pass. Regions are fractions (0…1, origin top left) of
/// the decoded frame, which is the sensor's picture before any rotation the file asks for: the app records in
/// landscape with no rotation, so it matches what was on screen.
public enum BrightnessReader {
    /// `limit`: read only the first seconds (a quick look at the regions' levels).
    public static func read(url: URL, source: CGRect, display: CGRect, limit: Double? = nil,
                            progress: (@Sendable (Double) -> Void)? = nil) async throws -> BrightnessSeries {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw BrightnessReaderError.noVideoTrack }
        let duration = try await asset.load(.duration).seconds
        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: asset) } catch { throw BrightnessReaderError.cannotRead(error.localizedDescription) }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        if let limit { reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: limit, preferredTimescale: 600)) }
        guard reader.startReading() else {
            throw BrightnessReaderError.cannotRead(reader.error?.localizedDescription ?? "unknown error")
        }
        var series = BrightnessSeries(times: [], source: [], display: [])
        var lastReport = -1.0
        while let sample = output.copyNextSampleBuffer() {
            guard let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let (s, d) = lumaMeans(pb, source, display)
            series.times.append(t); series.source.append(s); series.display.append(d)
            if let progress, duration > 0, t - lastReport > 0.25 { lastReport = t; progress(min(1, t / duration)) }
        }
        if reader.status == .failed { throw BrightnessReaderError.cannotRead(reader.error?.localizedDescription ?? "unknown error") }
        return series
    }

    static func lumaMeans(_ pb: CVPixelBuffer, _ a: CGRect, _ b: CGRect) -> (Double, Double) {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return (0, 0) }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let row = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        func mean(_ r: CGRect) -> Double {
            let x0 = max(0, min(w - 1, Int(r.minX * CGFloat(w)))), y0 = max(0, min(h - 1, Int(r.minY * CGFloat(h))))
            let x1 = max(x0 + 1, min(w, Int(r.maxX * CGFloat(w)))), y1 = max(y0 + 1, min(h, Int(r.maxY * CGFloat(h))))
            var sum = 0
            for y in y0..<y1 {
                let line = bytes + y * row
                for x in x0..<x1 { sum += Int(line[x]) }
            }
            return Double(sum) / Double((x1 - x0) * (y1 - y0))
        }
        return (mean(a), mean(b))
    }
}
