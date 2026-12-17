import AppKit

let sizes = [16, 32, 128, 256, 512]
let folder = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in sizes {
    for scale in 1...2 {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 72, y: 72, width: 880, height: 880), xRadius: 200, yRadius: 200)
        NSColor(srgbRed: 0.123, green: 0.124, blue: 0.16, alpha: 1).setFill()
        tile.fill()
        NSColor(srgbRed: 0.71, green: 0.635, blue: 0.98, alpha: 1).setFill()
        for (index, h) in [228, 520, 330, 520, 228].enumerated() {
            let mid = 512 + [0, 40, 0, -40, 0][index]
            let rect = NSRect(x: 240 + index * 116, y: mid - h / 2, width: 80, height: h)
            NSBezierPath(roundedRect: rect, xRadius: 40, yRadius: 40).fill()
        }
        NSGraphicsContext.current = nil
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
    }
}
