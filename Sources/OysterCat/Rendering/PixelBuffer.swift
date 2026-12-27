import Foundation
import CoreGraphics
import CoreText
import AppKit

/// Bit-for-bit equivalent of Win32 `PixelFormat.Format32bppPArgb` on little-endian macOS:
/// Each `UInt32` is `0xAARRGGBB` (memory bytes `[B, G, R, A]`, premultiplied alpha).
/// Its `CGContext` uses a top-left origin (`y` increases downward) matching GDI+ 1:1.
final class PixelBuffer {
    let width: Int
    let height: Int
    let strideBytes: Int
    let pixels: UnsafeMutablePointer<UInt32>
    let context: CGContext

    static let colorSpace = CGColorSpaceCreateDeviceRGB()
    static let bitmapInfo = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )

    init(width: Int, height: Int) {
        let w = max(1, width)
        let h = max(1, height)
        self.width = w
        self.height = h
        self.strideBytes = w * 4
        let count = w * h
        let ptr = UnsafeMutablePointer<UInt32>.allocate(capacity: count)
        ptr.initialize(repeating: 0, count: count)
        self.pixels = ptr

        guard let ctx = CGContext(
            data: ptr,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: PixelBuffer.colorSpace,
            bitmapInfo: PixelBuffer.bitmapInfo.rawValue
        ) else {
            fatalError("Failed to create PixelBuffer CGContext \(w)x\(h)")
        }
        // Flip coordinate system to top-left origin matching GDI+ / WinForms
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high
        self.context = ctx
    }

    deinit {
        pixels.deallocate()
    }

    func clear() {
        pixels.initialize(repeating: 0, count: width * height)
    }

    func clear(rect: CGRect) {
        let x0 = max(0, Int(floor(rect.minX)))
        let y0 = max(0, Int(floor(rect.minY)))
        let x1 = min(width - 1, Int(ceil(rect.maxX)))
        let y1 = min(height - 1, Int(ceil(rect.maxY)))
        if x1 < x0 || y1 < y0 { return }
        let span = x1 - x0 + 1
        for y in y0...y1 {
            (pixels + y * width + x0).initialize(repeating: 0, count: span)
        }
    }

    func makeCGImage() -> CGImage? {
        return context.makeImage()
    }

    /// Loads any PNG/image file into a premultiplied BGRA32 `PixelBuffer`.
    static func fromPNG(url: URL) -> PixelBuffer? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return fromCGImage(cg)
    }

    static func fromPNG(data: Data) -> PixelBuffer? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return fromCGImage(cg)
    }

    static func fromCGImage(_ cg: CGImage) -> PixelBuffer {
        let buf = PixelBuffer(width: cg.width, height: cg.height)
        // Draw upright in top-left flipped context: flip locally so image isn't inverted
        let ctx = buf.context
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(cg.height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        ctx.restoreGState()
        return buf
    }

    /// Creates a `PixelBuffer` directly from raw little-endian BGRA32 premultiplied bytes (e.g., `Parts.bin`).
    static func fromRawBGRA32(width: Int, height: Int, bytes: [UInt8]) -> PixelBuffer {
        let buf = PixelBuffer(width: width, height: height)
        let copyLen = min(bytes.count, width * height * 4)
        bytes.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                memcpy(buf.pixels, base, copyLen)
            }
        }
        return buf
    }
}

/// ARGB color helper matching `System.Drawing.Color` semantics.
struct ARGBColor: Equatable {
    var a: UInt8
    var r: UInt8
    var g: UInt8
    var b: UInt8

    init(a: Int = 255, r: Int, g: Int, b: Int) {
        self.a = UInt8(max(0, min(255, a)))
        self.r = UInt8(max(0, min(255, r)))
        self.g = UInt8(max(0, min(255, g)))
        self.b = UInt8(max(0, min(255, b)))
    }

    init(rgb: UInt32, alpha: Int = 255) {
        self.a = UInt8(max(0, min(255, alpha)))
        self.r = UInt8((rgb >> 16) & 0xFF)
        self.g = UInt8((rgb >> 8) & 0xFF)
        self.b = UInt8(rgb & 0xFF)
    }

    init(argb: UInt32) {
        self.a = UInt8((argb >> 24) & 0xFF)
        self.r = UInt8((argb >> 16) & 0xFF)
        self.g = UInt8((argb >> 8) & 0xFF)
        self.b = UInt8(argb & 0xFF)
    }

    var cgColor: CGColor {
        CGColor(
            colorSpace: PixelBuffer.colorSpace,
            components: [
                CGFloat(r) / 255.0,
                CGFloat(g) / 255.0,
                CGFloat(b) / 255.0,
                CGFloat(a) / 255.0
            ]
        )!
    }

    var nsColor: NSColor {
        NSColor(
            deviceRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: CGFloat(a) / 255.0
        )
    }

    func withAlpha(_ alpha: Int) -> ARGBColor {
        ARGBColor(a: alpha, r: Int(r), g: Int(g), b: Int(b))
    }

    static let clear = ARGBColor(a: 0, r: 0, g: 0, b: 0)
    static let white = ARGBColor(r: 255, g: 255, b: 255)
    static let black = ARGBColor(r: 0, g: 0, b: 0)
}

/// CoreGraphics drawing extensions to keep top-left GDI+ coordinates upright (images, text, rounded rects).
extension CGContext {
    /// Draws a `CGImage` upright inside a top-left-origin flipped `CGContext`.
    func drawImageTopLeft(_ image: CGImage, in rect: CGRect) {
        saveGState()
        translateBy(x: rect.minX, y: rect.maxY)
        scaleBy(x: 1, y: -1)
        draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        restoreGState()
    }

    /// Draws a cropped sub-region of a `CGImage` (specified in top-left source pixels) upright into `destRect`.
    func drawImageTopLeft(_ image: CGImage, from srcRect: CGRect, to destRect: CGRect) {
        if let cropped = image.cropping(to: srcRect) {
            drawImageTopLeft(cropped, in: destRect)
        }
    }

    /// Draws a `CGImage` mapped to a parallelogram defined by `(topLeft, topRight, bottomLeft)` — exact equivalent of GDI+ `DrawImage(img, PointF[3])`!
    func drawImageParallelogram(_ image: CGImage, topLeft p0: CGPoint, topRight p1: CGPoint, bottomLeft p2: CGPoint) {
        let w = CGFloat(image.width)
        let h = CGFloat(image.height)
        guard w > 0, h > 0 else { return }
        // In CoreGraphics, image (0,0) is bottom-left and (w,h) is top-right.
        // We want CG(0, h) -> p0, CG(w, h) -> p1, CG(0, 0) -> p2.
        // Affine transform: x' = a*x + c*y + tx, y' = b*x + d*y + ty
        // At (0,0): (tx, ty) = p2
        // At (w,0): (a*w + p2.x, b*w + p2.y) = p2 + (p1 - p0) => a = (p1.x - p0.x)/w, b = (p1.y - p0.y)/w
        // At (0,h): (c*h + p2.x, d*h + p2.y) = p0 => c = (p0.x - p2.x)/h, d = (p0.y - p2.y)/h
        let a = (p1.x - p0.x) / w
        let b = (p1.y - p0.y) / w
        let c = (p0.x - p2.x) / h
        let d = (p0.y - p2.y) / h
        let tx = p2.x
        let ty = p2.y
        saveGState()
        concatenate(CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty))
        draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        restoreGState()
    }

    /// Creates a rounded rectangle path with clamped corner radius.
    static func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
        let r = min(max(0, radius), min(rect.width, rect.height) * 0.5)
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    func fillRoundedRect(_ rect: CGRect, radius: CGFloat, color: ARGBColor) {
        setFillColor(color.cgColor)
        addPath(CGContext.roundedRectPath(rect, radius: radius))
        fillPath()
    }

    func strokeRoundedRect(_ rect: CGRect, radius: CGFloat, color: ARGBColor, lineWidth: CGFloat) {
        setStrokeColor(color.cgColor)
        setLineWidth(lineWidth)
        addPath(CGContext.roundedRectPath(rect, radius: radius))
        strokePath()
    }

    /// Draws single- or multi-line text cleanly upright in a top-left flipped `CGContext` using AppKit/CoreText.
    func drawTextTopLeft(
        _ text: String,
        in rect: CGRect,
        fontSize: CGFloat,
        weight: NSFont.Weight = .regular,
        color: ARGBColor,
        align: NSTextAlignment = .left,
        vCenter: Bool = true,
        lineBreak: NSLineBreakMode = .byTruncatingTail
    ) {
        if text.isEmpty { return }
        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        let para = NSMutableParagraphStyle()
        para.alignment = align
        para.lineBreakMode = lineBreak
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color.nsColor,
            .paragraphStyle: para
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let measured = attrStr.boundingRect(
            with: CGSize(width: max(1, rect.width), height: max(1, rect.height)),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        var drawRect = rect
        if vCenter && measured.height < rect.height {
            drawRect.origin.y = rect.minY + (rect.height - measured.height) * 0.5
            drawRect.size.height = measured.height + 2
        }
        saveGState()
        let prev = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: self, flipped: true)
        attrStr.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.current = prev
        restoreGState()
    }

    func measureText(_ text: String, fontSize: CGFloat, weight: NSFont.Weight = .regular, maxWidth: CGFloat = 10000) -> CGSize {
        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: maxWidth, height: 10000),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs
        )
        return CGSize(width: ceil(rect.width), height: ceil(rect.height))
    }
}
