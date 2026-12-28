// Draws the app icon: a bright window in front of shaded ones. Usage: swift icon.swift out.iconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    let tile = rounded(100, 100, 824, 824, 186)
    NSGradient(starting: NSColor(srgbRed: 0.09, green: 0.20, blue: 0.22, alpha: 1), ending: NSColor(srgbRed: 0.03, green: 0.07, blue: 0.09, alpha: 1))!.draw(in: tile, angle: -90)
    NSColor(srgbRed: 0.18, green: 0.36, blue: 0.38, alpha: 1).setFill(); rounded(400, 500, 400, 290, 44).fill()
    NSColor(srgbRed: 0.13, green: 0.27, blue: 0.29, alpha: 1).setFill(); rounded(224, 560, 330, 240, 44).fill()
    let shadow = NSShadow(); shadow.shadowBlurRadius = CGFloat(px) * 0.05; shadow.shadowColor = .black.withAlphaComponent(0.6); shadow.set()
    NSColor(srgbRed: 1, green: 0.95, blue: 0.84, alpha: 1).setFill(); rounded(232, 236, 480, 390, 52).fill()
    NSShadow().set()
    NSColor(srgbRed: 0.95, green: 0.62, blue: 0.27, alpha: 1).setFill(); rounded(282, 540, 150, 36, 18).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
