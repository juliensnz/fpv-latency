// Renders a synthetic 240 fps recording for screenshots and demos: a monitor flashing at 1 Hz on the left, goggles on the
// right showing it 5 to 6 frames later with a one-frame ramp, sensor noise on top. Writes the video and the regions
// the app would use beside it.
//   swift scripts/make-demo-video.swift <out.mov> [extra frames of delay]
import AVFoundation
import CoreGraphics
import Foundation

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "demo.mov")
let (w, h, fps, frames) = (1280, 720, 240, 240 * 9)
try? FileManager.default.removeItem(at: out)
let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 40_000_000],
])
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)

var seed: UInt64 = 42
func noise() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(Double(seed >> 11) / Double(1 << 53)) - 0.5 }
// per flash edge: the goggles' delay in frames (5 or 6) and whether the ramp shows a half-lit frame
let extra = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 0 : 0
let delays = (0..<40).map { k in [5, 5, 6, 5, 5, 6, 5, 5, 5, 6][k % 10] + extra }
func sourceLevel(_ f: Int) -> CGFloat { ((f + 60) / 120) % 2 == 1 ? 1 : 0 }   // edges every 120 frames, lit at 0.5 s
func gogglesLevel(_ f: Int) -> CGFloat {
    // the last source edge at or before f - delay
    for back in 0..<120 {
        let g = f - back
        let k = (g + 60) / 120
        guard g >= 0, (g + 60) % 120 == 0 else { continue }
        let d = delays[k % delays.count]
        if back < d { return gogglesLevel(g - 1) }          // that edge hasn't reached the goggles yet
        let target = sourceLevel(g)
        return back == d ? 0.5 : target   // one half-lit frame: the panel's ramp
    }
    return f < 0 ? 0 : sourceLevel(0)
}

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
for f in 0..<frames {
    while !input.isReadyForMoreMediaData { usleep(1000) }
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    guard let pb else { fatalError("no buffer") }
    CVPixelBufferLockBaseAddress(pb, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: w, height: h, bitsPerComponent: 8,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: 1, y: -1)   // top-left origin
    let n = noise() * 0.02
    func gray(_ v: CGFloat) -> CGColor { CGColor(srgbRed: v + n, green: v + n, blue: v * 0.98 + n, alpha: 1) }
    // room: wall and desk
    ctx.setFillColor(gray(0.11)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.setFillColor(gray(0.16)); ctx.fill(CGRect(x: 0, y: 500, width: w, height: 220))
    // the flashing monitor
    let s = sourceLevel(f) * 0.86 + 0.06
    ctx.setFillColor(gray(0.04)); ctx.fill(CGRect(x: 170, y: 150, width: 330, height: 240))
    ctx.fill(CGRect(x: 320, y: 390, width: 30, height: 110))
    ctx.setFillColor(gray(s)); ctx.fill(CGRect(x: 184, y: 164, width: 302, height: 212))
    // the goggles, with their two screens
    let g = gogglesLevel(f) * 0.62 + 0.10
    let body = CGPath(roundedRect: CGRect(x: 700, y: 230, width: 420, height: 190), cornerWidth: 70, cornerHeight: 70, transform: nil)
    ctx.setFillColor(gray(0.17)); ctx.addPath(body); ctx.fillPath()
    for x in [740, 932] as [CGFloat] {
        ctx.setFillColor(gray(g)); ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: 268, width: 150, height: 112), cornerWidth: 26, cornerHeight: 26, transform: nil)); ctx.fillPath()
    }
    CVPixelBufferUnlockBaseAddress(pb, [])
    adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: CMTimeScale(fps)))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
// regions as fractions of the frame: inside the monitor's screen, inside the left goggle screen
let regions = #"{"source":[[0.18,0.27],[0.18,0.22]],"display":[[0.6,0.4],[0.08,0.1]]}"#
try regions.write(to: out.appendingPathExtension("regions.json"), atomically: true, encoding: .utf8)
print("wrote", out.path, writer.status == .completed ? "" : "FAILED \(String(describing: writer.error))")
