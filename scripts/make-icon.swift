// Draws the app icon: the flash (a white step) and the goggles (a mint step, later), the gap between them being the
// latency the app measures. Writes App/Assets.xcassets/AppIcon.appiconset/icon-1024.png.
//   swift scripts/make-icon.swift
import AppKit
import CoreGraphics

let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
ctx.setFillColor(rgb(0x0b0b0c)); ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// faint frame grid: one column per frame
ctx.setStrokeColor(rgb(0x1f1f22)); ctx.setLineWidth(4)
for x in stride(from: 152, through: 872, by: 72) { ctx.move(to: CGPoint(x: x, y: 220)); ctx.addLine(to: CGPoint(x: x, y: 800)) }
ctx.strokePath()

func step(at x: CGFloat, ramp: CGFloat, low: CGFloat, high: CGFloat, color: CGColor) {
    ctx.setStrokeColor(color); ctx.setLineWidth(56); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: 140, y: low))
    ctx.addLine(to: CGPoint(x: x, y: low))
    ctx.addLine(to: CGPoint(x: x + ramp, y: high))
    ctx.addLine(to: CGPoint(x: 884, y: high))
    ctx.strokePath()
}
step(at: 300, ramp: 0, low: 400, high: 740, color: rgb(0xffffff))     // the source: one hard step
step(at: 560, ramp: 72, low: 290, high: 630, color: rgb(0x71f3c1))    // the goggles: later, over a frame (OverLap mint)

// the measured gap
ctx.setStrokeColor(rgb(0x71f3c1)); ctx.setLineWidth(10); ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 300, y: 850)); ctx.addLine(to: CGPoint(x: 560, y: 850)); ctx.strokePath()
for x in [300, 560] { ctx.move(to: CGPoint(x: x, y: 820)); ctx.addLine(to: CGPoint(x: x, y: 880)) }
ctx.strokePath()

let out = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: out.appending(path: "icon-1024.png"))
let contents = """
{"images":[{"filename":"icon-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}
"""
try contents.write(to: out.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
try #"{"info":{"author":"xcode","version":1}}"#.write(to: URL(fileURLWithPath: "App/Assets.xcassets/Contents.json"), atomically: true, encoding: .utf8)
print("wrote", out.path)
