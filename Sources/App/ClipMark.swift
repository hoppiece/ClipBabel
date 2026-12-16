import AppKit
import CoreText
import SwiftUI

// Shared by the ICNS generator and the monochrome menu bar template.
// Coordinates run downwards from the top left of a 1000-unit square.
enum ClipMark {
    enum Style { case regular, compact, tiny, menu }

    private static func glyph(_ text: String, font name: String, in rect: CGRect, on ctx: CGContext) {
        let preferred = CTFontCreateWithName(name as CFString, 1000, nil)
        let font = CTFontCreateForString(preferred, text as CFString, CFRange(location: 0, length: 1))
        var code = text.utf16.first!
        var id: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(font, &code, &id, 1),
            let path = CTFontCreatePathForGlyph(font, id, nil)
        else { return }
        let box = path.boundingBoxOfPath
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: rect.width / box.width, y: -rect.height / box.height)
        ctx.translateBy(x: -box.minX, y: -box.minY)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }

    // At menu bar scale the clip doubles as the slash between the two letters.
    private static func menuClip(_ ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: 510, y: 508)
        ctx.rotate(by: -3 * .pi / 4)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineWidth(66)
        let r: CGFloat = 126
        let tip: CGFloat = 535
        ctx.move(to: CGPoint(x: -r, y: tip - 2.6 * r))
        ctx.addLine(to: CGPoint(x: -r, y: -tip + r))
        ctx.addArc(
            center: CGPoint(x: 0, y: -tip + r), radius: r, startAngle: .pi, endAngle: 2 * .pi,
            clockwise: false)
        ctx.addLine(to: CGPoint(x: r, y: tip - 0.54 * r))
        ctx.addArc(
            center: CGPoint(x: 0.46 * r, y: tip - 0.54 * r), radius: 0.54 * r, startAngle: 0,
            endAngle: .pi, clockwise: false)
        ctx.addLine(to: CGPoint(x: -0.08 * r, y: -tip + 2 * r))
        ctx.strokePath()
    }

    // Only the clip fits inside the progress ring at menu bar scale.
    static func drawBusyClip(on ctx: CGContext, in rect: CGRect) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: rect.midX, y: rect.midY)
        ctx.scaleBy(x: rect.width / 1220, y: -rect.height / 1220)
        ctx.translateBy(x: -510, y: -508)
        menuClip(ctx)
    }

    private static func color(_ rgb: Int, alpha: CGFloat = 1) -> CGColor {
        NSColor(
            srgbRed: CGFloat(rgb >> 16) / 255,
            green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha
        ).cgColor
    }

    private static func cover(_ ctx: CGContext, tile: CGPath, scale: CGFloat) {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -12 * scale), blur: 23 * scale,
            color: color(0x0c1825, alpha: 0.27))
        ctx.setFillColor(color(0x334e78))
        ctx.addPath(tile)
        ctx.fillPath()
        ctx.restoreGState()

        // At 512 and 1024 px the cloth weave lands on whole pixels.
        guard scale >= 0.4 else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.addPath(tile)
        ctx.clip()
        let pitch = (5 * scale).rounded() / scale
        for offset in stride(from: pitch / 4, to: 1000, by: pitch) {
            ctx.move(to: CGPoint(x: offset, y: 0))
            ctx.addLine(to: CGPoint(x: offset, y: 1000))
        }
        ctx.setLineWidth(pitch / 2)
        ctx.setStrokeColor(color(0x101824, alpha: 0.05))
        ctx.strokePath()
        for offset in stride(from: pitch / 4, to: 1000, by: pitch) {
            ctx.move(to: CGPoint(x: 0, y: offset))
            ctx.addLine(to: CGPoint(x: 1000, y: offset))
        }
        ctx.setStrokeColor(color(0xfff4f3, alpha: 0.021))
        ctx.strokePath()
    }

    private static func cornerClip(_ ctx: CGContext, tile: CGPath, scale: CGFloat, style: Style) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let tiny = style == .tiny
        let width: CGFloat = tiny ? 160 : 125
        let length: CGFloat = tiny ? 450 : 415
        let weight: CGFloat = tiny ? 65 : (style == .compact ? 42 : 32)
        let radius = width * 0.72
        let bend = CGPoint(x: radius - width / 2, y: radius - 10)
        let anchor: CGFloat = tiny ? 938 : 955
        let pose = CGAffineTransform(translationX: anchor, y: 1000 - anchor)
            .rotated(by: .pi / 4).translatedBy(x: -width * 0.24, y: 0).rotated(by: -0.072)

        let clip = CGMutablePath()
        clip.move(to: CGPoint(x: width / 2, y: tiny ? 124 : 102))
        clip.addArc(
            center: CGPoint(x: 0, y: length - width / 2), radius: width / 2,
            startAngle: 0, endAngle: .pi, clockwise: false)
        clip.addArc(center: bend, radius: radius, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        clip.addLine(to: CGPoint(x: bend.x + radius, y: 200))

        // Tuck the return leg behind the upper right corner of the cover.
        let back = CGMutablePath()
        back.addRect(CGRect(x: width / 2 + weight / 2, y: 30, width: 175, height: 250), transform: pose)
        ctx.addRect(CGRect(x: -100, y: -100, width: 1200, height: 1200))
        ctx.addPath(tile.intersection(back))
        ctx.clip(using: .evenOdd)
        ctx.concatenate(pose)
        ctx.setLineCap(.round)
        ctx.setLineWidth(weight)
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -9 * scale), blur: 10 * scale,
            color: color(0x10182a, alpha: 0.36))
        ctx.setStrokeColor(color(0xdda951))
        ctx.addPath(clip)
        ctx.strokePath()
        ctx.restoreGState()

        if !tiny {
            ctx.translateBy(x: -3, y: -3)
            ctx.setLineWidth(weight * 0.71)
            ctx.setStrokeColor(color(0xffffff, alpha: 0.23))
            ctx.addPath(clip)
            ctx.strokePath()
        }
    }

    static func draw(on ctx: CGContext, in rect: CGRect, style: Style) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: rect.width / 1000, y: -rect.height / 1000)
        if style == .menu {
            ctx.setFillColor(NSColor.black.cgColor)
            glyph("あ", font: "HiraginoSans-W7", in: CGRect(x: 0, y: 0, width: 426, height: 426), on: ctx)
            glyph(
                "A", font: "HelveticaNeue-Bold", in: CGRect(x: 545, y: 569, width: 455, height: 429), on: ctx)
            menuClip(ctx)
            return
        }

        let tile = Path(
            roundedRect: CGRect(x: 0, y: 0, width: 1000, height: 1000),
            cornerRadius: 222, style: .continuous
        ).cgPath
        let scale = rect.width / 1000
        cover(ctx, tile: tile, scale: scale)
        let tiny = style == .tiny
        ctx.setFillColor(color(0xfffaed))
        if tiny {
            glyph("あ", font: "HiraginoSans-W7", in: CGRect(x: 85, y: 93, width: 395, height: 395), on: ctx)
            glyph(
                "A", font: "HelveticaNeue-Bold", in: CGRect(x: 508, y: 526, width: 405, height: 375), on: ctx)
        } else {
            glyph("あ", font: "HiraMinProN-W6", in: CGRect(x: 121, y: 124, width: 373, height: 369), on: ctx)
            glyph(
                "A", font: "Baskerville-SemiBold", in: CGRect(x: 489, y: 516, width: 396, height: 357),
                on: ctx)
        }
        ctx.setStrokeColor(color(0xfffaed, alpha: tiny ? 1 : 0.78))
        ctx.setLineWidth(tiny ? 54 : (style == .compact ? 25 : 13))
        ctx.move(to: CGPoint(x: 156, y: 844))
        ctx.addLine(to: tiny ? CGPoint(x: 555, y: 445) : CGPoint(x: 596, y: 404))
        ctx.strokePath()
        cornerClip(ctx, tile: tile, scale: scale, style: style)
    }
}
