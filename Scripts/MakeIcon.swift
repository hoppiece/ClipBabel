import AppKit

/// Render each macOS icon size directly from the shared vector mark.
@main
enum MakeIcon {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let suffix = scale == 1 ? "" : "@2x"
                let name = "icon_\(points)x\(points)\(suffix).png"
                try render(points * scale).write(to: directory.appendingPathComponent(name), options: .atomic)
            }
        }
    }

    static func render(_ pixels: Int) throws -> Data {
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0
            ), let graphics = NSGraphicsContext(bitmapImageRep: bitmap)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        let side = CGFloat(pixels)
        let inset = pixels == 16 ? 1 : (side * 100 / 1024).rounded()
        let rect = CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: inset, dy: inset)
        let style: ClipMark.Style = pixels <= 32 ? .tiny : (pixels <= 64 ? .compact : .regular)
        ClipMark.draw(on: graphics.cgContext, in: rect, style: style)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return png
    }
}
