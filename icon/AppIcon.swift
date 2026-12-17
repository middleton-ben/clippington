// Draws Clippington's app icon as a 1024×1024 PNG: a white macOS tile and a bow tie with a cobalt
// wing and an ember wing in tinted glass. Its knot is a glass square filled with a
// cobalt-and-ember mesh gradient, with two white viewfinder corners.
// Run it with icon/make-icon.sh, which also builds AppIcon.icns.

import AppKit
import SwiftUI
import CoreImage

let cobalt = hex(0x2440C9)
let ember = hex(0xF2541B)
let white = CGColor(gray: 1, alpha: 1)
let N = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}
func grad(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}
func continuous(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: r).cgPath
}

/// A 1024×1024 drawing surface in top-left coordinates.
final class Canvas {
    let ctx: CGContext
    init() {
        ctx = CGContext(data: nil, width: N, height: N, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(N)); ctx.scaleBy(x: 1, y: -1)
    }
    func fill(_ p: CGPath, _ c: CGColor) { ctx.addPath(p); ctx.setFillColor(c); ctx.fillPath() }

    /// Draws a full-canvas bitmap upright despite the flipped coordinates.
    func drawFull(_ img: CGImage) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(N)); ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: N, height: N))
        ctx.restoreGState()
    }
    func image() -> CGImage { ctx.makeImage()! }
}

func layer(_ draw: (Canvas) -> Void) -> CGImage { let c = Canvas(); draw(c); return c.image() }
func blurImage(_ img: CGImage, _ sigma: CGFloat) -> CGImage {
    let full = CGRect(x: 0, y: 0, width: N, height: N)
    let ci = CIImage(cgImage: img).clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: full)
    return CIContext().createCGImage(ci, from: full)!
}

// MARK: - Tile

/// The white tile on Apple's macOS icon grid, with a soft top-to-bottom tint, hairline edge and drop shadow.
func tile(_ c: Canvas) {
    let t = continuous(CGRect(x: 100, y: 100, width: 824, height: 824), 185)
    c.ctx.saveGState()
    c.ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 20, color: CGColor(gray: 0, alpha: 0.22))
    c.fill(t, white)
    c.ctx.restoreGState()
    c.ctx.saveGState(); c.ctx.addPath(t); c.ctx.clip()
    let g = grad([(0, white), (1, CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1))])
    c.ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
    c.ctx.restoreGState()
    c.ctx.addPath(t); c.ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.08)); c.ctx.setLineWidth(2); c.ctx.strokePath()
}

// MARK: - Mesh gradient square

/// Soft colour blobs on a paper-white base, so blue and orange meet along a curved, liquid seam.
/// Every blue blob at (x, y) has an orange partner at (1 − x, 1 − y): the square looks the same
/// turned upside down, with the colours swapped.
/// (x, y, radius as a fraction of the width, blue, its orange partner, strength)
let meshBlobs: [(CGFloat, CGFloat, CGFloat, UInt32, UInt32, CGFloat)] = [
    (0.06, 0.08, 0.62, 0x2440C9, 0xF2541B, 1.0),   // cobalt in the top-left corner
    (0.62, 0.00, 0.36, 0x3560DC, 0xF27A3A, 0.95),  // blue reaching along the top
    (0.00, 0.58, 0.34, 0x7F99E4, 0xF5A048, 0.9),   // lighter blue down the left
    (0.16, 0.22, 0.30, 0x1A2FA8, 0xE8390C, 0.55),  // deep core near the corner
    (0.74, 0.30, 0.28, 0x4A6FE2, 0xF38A3C, 0.65),  // a tongue curling into the other side
]

func meshLayer(_ r: CGRect) -> CGImage {
    layer { c in
        c.fill(CGPath(rect: r.insetBy(dx: -90, dy: -90), transform: nil), hex(0xF6F4EF))
        // Each blue blob, then its orange partner, so neither side sits on top of the other.
        for (x, y, rad, blue, orange, a) in meshBlobs {
            for (px, py, color) in [(x, y, blue), (1 - x, 1 - y, orange)] {
                let p = CGPoint(x: r.minX + px * r.width, y: r.minY + py * r.height)
                // Hold the colour, then fall off, so blobs stay vivid and the seam stays paper-white.
                let g = grad([(0, hex(color, a)), (0.5, hex(color, a * 0.8)), (1, hex(color, 0))])
                c.ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: rad * r.width, options: [])
            }
        }
    }
}

/// A thin rim just inside the square's edge, blue to orange from corner to corner.
func rimLayer(_ shape: CGPath, _ r: CGRect) -> CGImage {
    layer { c in
        c.ctx.addPath(shape); c.ctx.setLineWidth(20); c.ctx.replacePathWithStrokedPath(); c.ctx.clip()
        let rim = grad([(0.00, hex(0x3346E6)), (0.30, hex(0x5A7BE6)), (0.70, hex(0xF5A048)), (1.00, hex(0xF2541B))])
        c.ctx.drawLinearGradient(rim, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX, y: r.maxY), options: [])
    }
}

/// The glass square: the mesh and rim, clipped to the shape, with a bright edge.
func glassSquare(_ c: Canvas, _ r: CGRect, radius: CGFloat) {
    let shape = continuous(r, radius)
    let body = blurImage(meshLayer(r), 8)
    let rim = blurImage(rimLayer(shape, r), 1.5)
    c.drawFull(layer { l in
        l.ctx.addPath(shape); l.ctx.clip()
        l.drawFull(body); l.drawFull(rim)
    })
    c.ctx.saveGState(); c.ctx.addPath(shape); c.ctx.clip()
    c.ctx.addPath(shape); c.ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.5)); c.ctx.setLineWidth(6); c.ctx.strokePath()
    c.ctx.restoreGState()
}

// MARK: - Bow tie

/// One wing of the bow tie, pointing left (dir = -1) or right (dir = 1) from the knot.
func wing(cx: CGFloat, cy: CGFloat, dir: CGFloat) -> CGPath {
    let inner = cx + dir * 70, outer = cx + dir * 300
    let p = CGMutablePath()
    p.move(to: CGPoint(x: inner, y: cy - 62))
    p.addQuadCurve(to: CGPoint(x: outer, y: cy - 150), control: CGPoint(x: cx + dir * 180, y: cy - 108))
    p.addQuadCurve(to: CGPoint(x: outer, y: cy + 150), control: CGPoint(x: outer - dir * 44, y: cy))
    p.addQuadCurve(to: CGPoint(x: inner, y: cy + 62), control: CGPoint(x: cx + dir * 180, y: cy + 108))
    p.closeSubpath()
    // Round the wing's points so it reads as cloth, not a hard triangle.
    return p.union(p.copy(strokingWithWidth: 40, lineCap: .round, lineJoin: .round, miterLimit: 10))
}

/// One viewfinder corner as a filled outline. `corner` is 0 for top-left, 2 for bottom-right.
func bracket(_ sel: CGRect, corner: Int, arm: CGFloat, width: CGFloat) -> CGPath {
    let (x, y, dx, dy): (CGFloat, CGFloat, CGFloat, CGFloat) =
        corner == 0 ? (sel.minX, sel.minY, 1, 1) : (sel.maxX, sel.maxY, -1, -1)
    let p = CGMutablePath()
    p.move(to: CGPoint(x: x, y: y + dy * arm))
    p.addLine(to: CGPoint(x: x, y: y))
    p.addLine(to: CGPoint(x: x + dx * arm, y: y))
    return p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10).normalized()
}

/// Tinted Liquid Glass: coloured glass over a blur of what's behind it, a sheen from its outer
/// corner and a bright inner rim.
func tintedGlass(_ c: Canvas, _ shape: CGPath, _ color: CGColor, sheenFromMax: Bool) {
    let blurred = blurImage(c.image(), 12)
    c.ctx.saveGState(); c.ctx.addPath(shape); c.ctx.clip()
    c.drawFull(blurred)
    c.fill(shape, color.copy(alpha: 0.9)!)
    let b = shape.boundingBox
    let sheen = grad([(0, CGColor(gray: 1, alpha: 0.30)), (0.5, CGColor(gray: 1, alpha: 0.05)), (1, CGColor(gray: 1, alpha: 0))])
    let outer = sheenFromMax ? CGPoint(x: b.maxX, y: b.maxY) : CGPoint(x: b.minX, y: b.minY)
    c.ctx.drawLinearGradient(sheen, start: outer, end: CGPoint(x: b.midX, y: b.midY), options: [.drawsAfterEndLocation])
    c.ctx.addPath(shape); c.ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.65)); c.ctx.setLineWidth(6); c.ctx.strokePath()
    c.ctx.restoreGState()
}

// MARK: - Icon

let c = Canvas()
tile(c)

let cx: CGFloat = 512, cy: CGFloat = 512
// A soft shadow under the whole tie, like the one on every screenshot.
c.ctx.saveGState()
c.ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 30, color: CGColor(gray: 0, alpha: 0.20))
c.fill(wing(cx: cx, cy: cy, dir: -1).union(wing(cx: cx, cy: cy, dir: 1)), white)
c.ctx.restoreGState()
tintedGlass(c, wing(cx: cx, cy: cy, dir: -1), cobalt, sheenFromMax: false)
tintedGlass(c, wing(cx: cx, cy: cy, dir: 1), ember, sheenFromMax: true)

let knot = CGRect(x: cx - 132, y: cy - 132, width: 264, height: 264)
c.ctx.saveGState()
c.ctx.setShadow(offset: CGSize(width: 0, height: 8), blur: 20, color: CGColor(gray: 0, alpha: 0.25))
c.fill(continuous(knot, 64), white)
c.ctx.restoreGState()
glassSquare(c, knot, radius: 64)
let sel = knot.insetBy(dx: 56, dy: 56)
c.fill(bracket(sel, corner: 0, arm: 56, width: 24), white)
c.fill(bracket(sel, corner: 2, arm: 56, width: 24), white)

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png")
try! NSBitmapImageRep(cgImage: c.image()).representation(using: .png, properties: [:])!.write(to: out)
print("wrote \(out.path)")
