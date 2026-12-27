import Foundation
import CoreGraphics
import Dispatch

// Volumetric 3D ellipsoid ray-caster, integral-image silhouette rounding, outline pass,
// SWAR 4x4 coverage downsampling, and direct premultiplied BGRA32 compositing.
extension Cat {
    // Coverage of a desktop pixel in supersampled model space. For the
    // smallest cursor one display pixel spans almost three source samples.
    // Integrating their actual overlap keeps fine whiskers and glints from
    // winking out during slow motion. At magnification this becomes bilinear.
    struct Footprint {
        let first: Int
        let a: UInt64
        let b: UInt64
        let c: UInt64
        let d: UInt64

        @inline(__always)
        init(center: Double, width: Double) {
            let f = Int(floor(center)) - 1
            self.first = f
            let left = center - Double(f) - 0.5 * width
            let k = 256.0 / width
            let aVal = UInt64(Ease.bound((0.5 - left) * k + 0.5, 0.0, 256.0))
            let ab = UInt64(Ease.bound((1.5 - left) * k + 0.5, 0.0, 256.0))
            let abc = UInt64(Ease.bound((2.5 - left) * k + 0.5, 0.0, 256.0))
            self.a = aVal
            self.b = ab &- aVal
            self.c = abc &- ab
            self.d = 256 &- abc
        }

        private static let mask: UInt64 = 0x00ff00ff00ff00ff
        private static let half: UInt64 = 0x0080008000800080

        @inline(__always)
        private static func channels(_ color: UInt32) -> UInt64 {
            let v = UInt64(color)
            return (v | (v << 24)) & mask
        }

        @inline(__always)
        func row(_ src: UnsafePointer<UInt32>) -> UInt64 {
            let p = src.advanced(by: first)
            var sum = Self.channels(p[1]) &* b &+ Self.channels(p[2]) &* c
            if a != 0 { sum = sum &+ Self.channels(p[0]) &* a }
            if d != 0 { sum = sum &+ Self.channels(p[3]) &* d }
            return ((sum &+ Self.half) >> 8) & Self.mask
        }

        @inline(__always)
        func sample(_ src: UnsafePointer<UInt32>, stride: Int, x: Footprint) -> UInt32 {
            var sum = x.row(src.advanced(by: stride)) &* b &+ x.row(src.advanced(by: stride * 2)) &* c
            if a != 0 { sum = sum &+ x.row(src) &* a }
            if d != 0 { sum = sum &+ x.row(src.advanced(by: stride * 3)) &* d }
            let color = ((sum &+ Self.half) >> 8) & Self.mask
            return UInt32(truncatingIfNeeded: color | (color >> 24))
        }
    }

    func clear() {
        if dirtyX1 >= dirtyX0 && dirtyY1 >= dirtyY0 {
            let x0 = max(0, dirtyX0)
            let x1 = min(w - 1, dirtyX1)
            let y0 = max(0, dirtyY0)
            let y1 = min(h - 1, dirtyY1)
            let rowSpan = x1 - x0 + 1
            if rowSpan > 0 && y1 >= y0 {
                let byteSpan = rowSpan * 4
                for y in y0...y1 {
                    let off = y * w + x0
                    memset(parts.advanced(by: off), 0, rowSpan)
                    memset(pixels.advanced(by: off), 0, byteSpan)
                }
            }
        }
        xMin = w
        yMin = h
        xMax = 0
        yMax = 0
    }

    func round(_ center: V, _ size: Double, _ part: Int) {
        let y = center.dot(Axes.camera.up) - p.offset.y
        if y < size - 0.3 && part < Self.tailPart {
            let fraction = Ease.bound(y / size, 0.24, 1.0)
            let r = size * pow(fraction, 0.26)
            oval(center, Axes.camera, r, size * fraction, r, part)
        } else {
            ball(center, Float(size), part)
        }
    }

    // Intersect camera rays with an oriented ellipsoid. Precompute the
    // quadratic coefficients once per joint and keep only the nearest sample.
    func oval(_ center: V, _ axes: Axes, _ a: Double, _ b: Double, _ c: Double, _ part: Int) {
        let ia = 1.0 / a, ib = 1.0 / b, ic = 1.0 / c
        let u = axes.side * ia
        let v = axes.up * ib
        let q = axes.nose * ic
        let xx = Float(u.x * u.x + v.x * v.x + q.x * q.x)
        let yy = Float(u.y * u.y + v.y * v.y + q.y * q.y)
        let zz = Float(u.z * u.z + v.z * v.z + q.z * q.z)
        let izz: Float = 1.0 / zz
        let xy = Float(u.x * u.y + v.x * v.y + q.x * q.y)
        let xz = Float(u.x * u.z + v.x * v.z + q.x * q.z)
        let yz = Float(u.y * u.z + v.y * v.z + q.y * q.z)
        span(
            center,
            Float(max(a, max(b, c))),
            part,
            xx - xz * xz * izz,
            yy - yz * yz * izz,
            2.0 * (xy - xz * yz * izz),
            -xz * izz,
            -yz * izz,
            izz
        )
    }

    func ball(_ center: V, _ size: Float, _ part: Int) {
        let k = size * size
        span(center, size, part, 1.0 / k, 1.0 / k, 0, 0, 0, k)
    }

    func span(_ center: V, _ r: Float, _ part: Int, _ xx: Float, _ yy: Float, _ xy: Float, _ zx: Float, _ zy: Float, _ zz: Float) {
        let fsamples = Float(samples)
        let cx = Float((center.x + Double(Self.x0)) * Double(samples) - 0.5)
        let cy = Float((center.y + Double(Self.y0)) * Double(samples) - 0.5)
        let x0 = max(radius + 1, Int(cx - r * fsamples))
        let x1 = min(w - radius - 2, Int(cx + r * fsamples))
        let y0 = max(radius + 1, Int(cy - r * fsamples))
        let y1 = min(h - radius - 2, Int(cy + r * fsamples))
        if x0 > x1 || y0 > y1 { return }

        if x0 < xMin { xMin = x0 }
        if x1 > xMax { xMax = x1 }
        if y0 < yMin { yMin = y0 }
        if y1 > yMax { yMax = y1 }

        let k: Float = 1.0 / fsamples
        let rZ = sqrtf(zz)
        let cz = Float(center.z)
        let inv2xx: Float = 0.5 / xx
        let fourXX: Float = 4.0 * xx
        let bPart = UInt8(part)
        let mayFuse = part == Self.trunkPart || (part >= Self.legPart && part < Self.tipPart)

        let pParts = parts
        let pDepth = depth
        let stride = w

        if !mayFuse {
            // Fast path (~70% of spheres): analytical exact ellipse X-chord + early Z-cull before sqrt!
            for y in y0...y1 {
                let dy = (Float(y) - cy) * k
                let line = 1.0 - yy * dy * dy
                let skew = dy * xy
                let disc = skew * skew + fourXX * line
                if disc <= 0 { continue }
                let half = sqrtf(disc) * inv2xx
                let mid = -skew * inv2xx
                var rx0 = Int(ceilf(cx + (mid - half) * fsamples))
                var rx1 = Int(floorf(cx + (mid + half) * fsamples))
                if rx0 < x0 { rx0 = x0 }
                if rx1 > x1 { rx1 = x1 }
                if rx0 > rx1 { continue }

                let z0 = cz + dy * zy
                let rowOff = y * stride + rx0
                var bp = pParts.advanced(by: rowOff)
                var dp = pDepth.advanced(by: rowOff)
                var dx = (Float(rx0) - cx) * k
                var x = rx0
                while x <= rx1 {
                    let inside = line - dx * (xx * dx + skew)
                    if inside > 0 {
                        let zBase = z0 + dx * zx
                        let old = bp.pointee
                        if old == 0 || zBase + rZ > dp.pointee {
                            let z = zBase + sqrtf(inside * zz)
                            if old == 0 || z > dp.pointee {
                                bp.pointee = bPart
                                dp.pointee = z
                            }
                        }
                    }
                    x &+= 1
                    dx += k
                    bp = bp.advanced(by: 1)
                    dp = dp.advanced(by: 1)
                }
            }
        } else {
            // Limb-socket smooth-max fusion path with exact analytical X-chord!
            let fuseK: Float = 7.2
            let invFuseK: Float = 1.0 / fuseK
            let isTrunk = part == Self.trunkPart
            let legByte = UInt8(Self.legPart)
            let tipByte = UInt8(Self.tipPart)
            let trunkByte = UInt8(Self.trunkPart)

            for y in y0...y1 {
                let dy = (Float(y) - cy) * k
                let line = 1.0 - yy * dy * dy
                let skew = dy * xy
                let disc = skew * skew + fourXX * line
                if disc <= 0 { continue }
                let half = sqrtf(disc) * inv2xx
                let mid = -skew * inv2xx
                var rx0 = Int(ceilf(cx + (mid - half) * fsamples))
                var rx1 = Int(floorf(cx + (mid + half) * fsamples))
                if rx0 < x0 { rx0 = x0 }
                if rx1 > x1 { rx1 = x1 }
                if rx0 > rx1 { continue }

                let z0 = cz + dy * zy
                let rowOff = y * stride + rx0
                var bp = pParts.advanced(by: rowOff)
                var dp = pDepth.advanced(by: rowOff)
                var dx = (Float(rx0) - cx) * k
                var x = rx0
                while x <= rx1 {
                    let inside = line - dx * (xx * dx + skew)
                    if inside > 0 {
                        let zBase = z0 + dx * zx
                        let old = bp.pointee
                        if old != 0 {
                            let zOld = dp.pointee
                            let fuse = isTrunk ? (old >= legByte && old < tipByte) : (old == trunkByte)
                            if zBase + rZ > (fuse ? zOld - fuseK : zOld) {
                                let z = zBase + sqrtf(inside * zz)
                                if fuse {
                                    let diff = z - zOld
                                    let adiff = diff < 0 ? -diff : diff
                                    if adiff < fuseK {
                                        let f = (fuseK - adiff) * invFuseK
                                        dp.pointee = (diff > 0 ? z : zOld) + f * f * (fuseK * 0.25)
                                        if diff > 0 { bp.pointee = bPart }
                                        x &+= 1
                                        dx += k
                                        bp = bp.advanced(by: 1)
                                        dp = dp.advanced(by: 1)
                                        continue
                                    }
                                }
                                if z > zOld {
                                    bp.pointee = bPart
                                    dp.pointee = z
                                }
                            }
                        } else {
                            bp.pointee = bPart
                            dp.pointee = zBase + sqrtf(inside * zz)
                        }
                    }
                    x &+= 1
                    dx += k
                    bp = bp.advanced(by: 1)
                    dp = dp.advanced(by: 1)
                }
            }
        }
    }

    static func stampSoftEllipse(
        _ dstBase: UnsafeMutablePointer<UInt32>,
        width: Int,
        height: Int,
        cx: Float,
        cy: Float,
        rx: Float,
        ry: Float,
        maxAlpha: Int
    ) {
        if rx < 1.0 || ry < 1.0 || maxAlpha <= 0 { return }
        let x0 = max(0, Int(floorf(cx - rx)))
        let x1 = min(width - 1, Int(ceilf(cx + rx)))
        let y0 = max(0, Int(floorf(cy - ry)))
        let y1 = min(height - 1, Int(ceilf(cy + ry)))
        if x0 > x1 || y0 > y1 { return }

        let invRx2: Float = 1.0 / (rx * rx)
        let invRy2: Float = 1.0 / (ry * ry)
        let fMaxAlpha = Float(maxAlpha)

        for y in y0...y1 {
            let dy = (Float(y) + 0.5) - cy
            let dy2 = dy * dy * invRy2
            if dy2 >= 1.0 { continue }
            let maxDx = rx * sqrtf(1.0 - dy2)
            let rx0 = max(x0, Int(floorf(cx - maxDx)))
            let rx1 = min(x1, Int(ceilf(cx + maxDx)))
            if rx0 > rx1 { continue }

            var dst = dstBase.advanced(by: y * width + rx0)
            var x = rx0
            while x <= rx1 {
                let dx = (Float(x) + 0.5) - cx
                let r2 = dx * dx * invRx2 + dy2
                if r2 < 1.0 {
                    let fall = 1.0 - r2
                    let sa = UInt32(fMaxAlpha * fall * fall + 0.5)
                    if sa > 0 {
                        // Premultiplied shadow ink (RGB 45, 32, 31)
                        let sr = (45 &* sa &+ 127) / 255
                        let sg = (32 &* sa &+ 127) / 255
                        let sb = (31 &* sa &+ 127) / 255
                        let bg = dst.pointee
                        if bg == 0 {
                            dst.pointee = (sa << 24) | (sr << 16) | (sg << 8) | sb
                        } else {
                            let isa = 255 &- sa
                            var da = sa &+ ((((bg >> 24) & 255) &* isa &+ 127) / 255)
                            var dr = sr &+ ((((bg >> 16) & 255) &* isa &+ 127) / 255)
                            var dg = sg &+ ((((bg >> 8) & 255) &* isa &+ 127) / 255)
                            var db = sb &+ (((bg & 255) &* isa &+ 127) / 255)
                            if da > 255 { da = 255 }
                            if dr > 255 { dr = 255 }
                            if dg > 255 { dg = 255 }
                            if db > 255 { db = 255 }
                            dst.pointee = (da << 24) | (dr << 16) | (dg << 8) | db
                        }
                    }
                }
                x &+= 1
                dst = dst.advanced(by: 1)
            }
        }
    }

    func shadowDirect(_ pDstBase: UnsafeMutablePointer<UInt32>, width: Int, height: Int, drawX: Float, drawY: Float, unit: Float) {
        let a = hips, b = chest
        let l = a.dot(Axes.camera.up), r = b.dot(Axes.camera.up)
        let x1 = Float(a.x + l * 0.23)
        let y1 = Float(Axes.below * (a.dot(Axes.camera.nose) + l * 0.08))
        let x2 = Float(b.x + r * 0.23)
        let y2 = Float(Axes.below * (b.dot(Axes.camera.nose) + r * 0.08))
        let alt = max(0.0, min(l, r) - 22.0)
        let shrink = 1.0 / (1.0 + alt * 0.012)
        let bodyAlpha = max(6, Int((32.0 * shrink * shrink).rounded(.toNearestOrEven)))
        let cx = drawX + (x1 + x2) * 0.5 * unit
        let cy = drawY + (y1 + y2) * 0.5 * unit
        let rx = (abs(x1 - x2) * 0.5 + Float(28.0 * shrink)) * unit
        let ry = (abs(y1 - y2) * 0.5 + Float(10.8 * shrink)) * unit
        Self.stampSoftEllipse(pDstBase, width: width, height: height, cx: cx, cy: cy, rx: rx, ry: ry, maxAlpha: bodyAlpha)

        // The head casts a soft separate lobe. Keep it on the ground while
        // the ears, muzzle and paws bob above it.
        let hh = head.dot(Axes.camera.up)
        let hx = drawX + Float(head.x + hh * 0.20) * unit
        let hy = drawY + Float(Axes.below * (head.dot(Axes.camera.nose) + hh * 0.08)) * unit
        Self.stampSoftEllipse(
            pDstBase, width: width, height: height,
            cx: hx, cy: hy, rx: 24.0 * unit, ry: 10.0 * unit,
            maxAlpha: Int(21.0 * Ease.ramp(hh, 110.0, 17.0))
        )

        for k in 0..<4 {
            let foot = pawCenters[k]
            let heightVal = foot.dot(Axes.camera.up)
            if heightVal > 25.0 { continue }
            let contact = Ease.ramp(heightVal, 25.0, 4.0)
            let footAlpha = Int(46.0 * contact)
            let fx = drawX + Float(foot.x) * unit
            let fy = drawY + Float(Axes.below * foot.dot(Axes.camera.nose)) * unit
            let rad = Float(15.0 - 3.0 * contact) * unit
            Self.stampSoftEllipse(pDstBase, width: width, height: height, cx: fx, cy: fy, rx: rad, ry: rad * 0.44, maxAlpha: footAlpha)
        }

        if yarnRadius > 2.0 {
            let yx = drawX + Float(yarnPos.x) * unit
            let yy = drawY + Float(Axes.below * yarnPos.dot(Axes.camera.nose)) * unit
            let ys = Float(yarnRadius * 1.25) * unit
            Self.stampSoftEllipse(pDstBase, width: width, height: height, cx: yx, cy: yy, rx: ys, ry: ys * 0.38, maxAlpha: 20)
        }
    }

    // Direct zero-copy desktop path: renders soft shadow + supersampled 3D surface directly
    // into destination premultiplied BGRA32 PixelBuffer with zero CoreGraphics overhead on normal frames!
    func drawDirect(dest: PixelBuffer, drawX: Float, drawY: Float, unit: Float, coat id: Int, posture pose: Posture, time clock: Double) {
        p = pose
        coat = id
        beat = clock
        clear()
        solve()
        palette()
        build()

        let destW = dest.width
        let destH = dest.height
        let dstPixels = dest.pixels

        // Direct pure-pointer soft contact shadow
        shadowDirect(dstPixels, width: destW, height: destH, drawX: drawX, drawY: drawY, unit: unit)

        if xMin <= xMax && yMin <= yMax {
            soften()
            outline(border)
            let pad = radius + softD + 2
            dirtyX0 = xMin - pad
            dirtyX1 = xMax + pad
            dirtyY0 = yMin - pad
            dirtyY1 = yMax + pad

            let k: Float = 1.0 / Float(samples)
            let gap = max(1, Int((0.6 * Double(samples)).rounded(.toNearestOrEven)))
            let gapW = gap * w
            let nz: Float = 2.0 * k
            let spanY = yMax - yMin + 1
            let area = spanY * (xMax - xMin + 1)

            if area >= 9000 && ProcessInfo.processInfo.processorCount >= 4 && spanY >= 24 {
                let chunks = min(4, spanY / 12)
                let step = (spanY + chunks - 1) / chunks
                let yMinLocal = yMin
                let yMaxLocal = yMax
                DispatchQueue.concurrentPerform(iterations: chunks) { c in
                    let ys = yMinLocal + c * step
                    let ye = min(yMaxLocal, ys + step - 1)
                    if ys <= ye {
                        self.paintRows(ys, ye, gap, gapW, k, nz)
                    }
                }
            } else {
                paintRows(yMin, yMax, gap, gapW, k, nz)
            }

            // Resolve coverage in premultiplied alpha before compositing onto shadow.
            let sxMin = max(0, xMin - radius - 2)
            let syMin = max(0, yMin - radius - 2)
            let sxMax = min(w - 2, xMax + radius + 2)
            let syMax = min(h - 2, yMax + radius + 2)

            let scaleToScreen = unit / Float(samples)
            let dx0 = max(0, Int(floorf(drawX + Float(sxMin - Self.x0 * samples) * scaleToScreen)))
            let dy0 = max(0, Int(floorf(drawY + Float(syMin - Self.y0 * samples) * scaleToScreen)))
            let dx1 = min(destW - 1, Int(ceilf(drawX + Float(sxMax - Self.x0 * samples) * scaleToScreen)))
            let dy1 = min(destH - 1, Int(ceilf(drawY + Float(syMax - Self.y0 * samples) * scaleToScreen)))

            if dx0 <= dx1 && dy0 <= dy1 {
                let invScale = Double(samples) / Double(unit)
                let baseSx = (Double(dx0) + 0.5 - Double(drawX)) * invScale + Double(Self.x0 * samples) - 0.5
                let baseSy = (Double(dy0) + 0.5 - Double(drawY)) * invScale + Double(Self.y0 * samples) - 0.5
                let widthVal = Ease.bound(invScale, 1.0, 3.0)
                let count = dx1 - dx0 + 1
                let srcBase = UnsafePointer<UInt32>(pixels)
                let srcW = w
                let srcH = h

                withUnsafeTemporaryAllocation(of: Footprint.self, capacity: count) { columns in
                    for j in 0..<count {
                        columns[j] = Footprint(center: baseSx + Double(j) * invScale, width: widthVal)
                    }
                    let colBase = columns.baseAddress!

                    for dy in dy0...dy1 {
                        let row = Footprint(center: baseSy + Double(dy - dy0) * invScale, width: widthVal)
                        if row.first < 0 || row.first > srcH - 4 { continue }
                        let src = srcBase.advanced(by: row.first * srcW)
                        var dst = dstPixels.advanced(by: dy * destW + dx0)

                        var j = 0
                        while j < count {
                            let col = colBase[j]
                            if col.first >= 0 && col.first <= srcW - 4 {
                                let color = row.sample(src, stride: srcW, x: col)
                                let sa = color >> 24
                                if sa != 0 {
                                    let sr = (color >> 16) & 255
                                    let sg = (color >> 8) & 255
                                    let sb = color & 255
                                    if sa >= 255 {
                                        dst.pointee = 0xff000000 | (sr << 16) | (sg << 8) | sb
                                    } else {
                                        let bg = dst.pointee
                                        if bg == 0 {
                                            dst.pointee = (sa << 24) | (sr << 16) | (sg << 8) | sb
                                        } else {
                                            let isa = 255 &- sa
                                            var da = sa &+ ((((bg >> 24) & 255) &* isa &+ 127) / 255)
                                            var dr = sr &+ ((((bg >> 16) & 255) &* isa &+ 127) / 255)
                                            var dg = sg &+ ((((bg >> 8) & 255) &* isa &+ 127) / 255)
                                            var db = sb &+ (((bg & 255) &* isa &+ 127) / 255)
                                            if da > 255 { da = 255 }
                                            if dr > 255 { dr = 255 }
                                            if dg > 255 { dg = 255 }
                                            if db > 255 { db = 255 }
                                            dst.pointee = (da << 24) | (dr << 16) | (dg << 8) | db
                                        }
                                    }
                                }
                            }
                            j &+= 1
                            dst = dst.advanced(by: 1)
                        }
                    }
                }
            }
        }

        let hasAccents = p.slapL > 0.02 || p.slapR > 0.02 || p.spinner > 0.02 || p.snooze > 0.02 ||
            p.hearts > 0.02 || p.stars > 0.02 || p.call > 0.02 || yarnRadius >= 3.0
        if hasAccents {
            let g = dest.context
            g.saveGState()
            g.translateBy(x: CGFloat(drawX), y: CGFloat(drawY))
            g.scaleBy(x: CGFloat(unit), y: CGFloat(unit))
            accents(g)
            g.restoreGState()
        }
    }

    // Grow the union of all parts once using fast branch-free horizontal runs.
    func outline(_ color: UInt32) {
        let pParts = parts
        let pPix = pixels
        let stride = w
        let rad = radius
        let rimTable = rim

        for y in yMin...yMax {
            let row = y * stride
            let pr = pParts.advanced(by: row)
            var x = xMin
            while x <= xMax {
                if pr[x] == 0 {
                    x &+= 1
                    continue
                }
                let lo = x
                while x <= xMax && pr[x] != 0 {
                    x &+= 1
                }
                for j in -rad...rad {
                    let d = rimTable[j < 0 ? -j : j]
                    let start = row + j * stride + lo - d
                    let end = row + j * stride + x + d
                    var dst = pPix.advanced(by: start)
                    let endPtr = pPix.advanced(by: end)
                    while dst < endPtr {
                        dst.pointee = color
                        dst = dst.advanced(by: 1)
                    }
                }
            }
        }
    }

    // Round the union (in particular ears, cheeks and folded legs) at model
    // scale. Filter the coverage only, never blur a marking into another part.
    func soften() {
        let d = softD
        let left = xMin - d - 1
        let right = xMax + d
        let top = yMin - d - 1
        let bottom = yMax + d
        let fullArea = Int32((2 * d + 1) * (2 * d + 1))
        let low = Int32(0.472 * Double(fullArea))
        let stride = w
        let up = stride * (d + 1)
        let down = stride * d

        let pParts = parts
        let pDepth = depth
        let pInt = integral

        // Zero top boundary row
        memset(pInt.advanced(by: top * stride + left), 0, (right - left + 1) * MemoryLayout<Int32>.size)

        for y in (top + 1)...bottom {
            var sum: Int32 = 0
            let rowOff = y * stride
            var cur = pInt.advanced(by: rowOff + left)
            var prev = cur.advanced(by: -stride)
            var bp = pParts.advanced(by: rowOff + left + 1)
            cur.pointee = 0
            cur = cur.advanced(by: 1)
            prev = prev.advanced(by: 1)
            var x = left + 1
            while x <= right {
                if bp.pointee != 0 { sum &+= 1 }
                cur.pointee = sum &+ prev.pointee
                x &+= 1
                cur = cur.advanced(by: 1)
                prev = prev.advanced(by: 1)
                bp = bp.advanced(by: 1)
            }
        }

        for y in yMin...yMax {
            let row = y * stride
            var x = xMin
            var i = row + xMin
            while x <= xMax {
                let score = pInt[i + down + d] &- pInt[i + down - d - 1] &- pInt[i - up + d] &+ pInt[i - up - d - 1]
                if score == fullArea && pParts[i] != 0 {
                    x &+= 1; i &+= 1
                    continue
                }
                if score < low {
                    pParts[i] = 0
                    x &+= 1; i &+= 1
                    continue
                }
                if pParts[i] != 0 {
                    x &+= 1; i &+= 1
                    continue
                }
                for n in 1...d {
                    let j = pParts[i + n] != 0 ? i + n
                        : pParts[i + stride * n] != 0 ? i + stride * n
                        : pParts[i - n] != 0 ? i - n
                        : i - stride * n
                    if pParts[j] == 0 { continue }
                    pParts[i] = pParts[j]
                    pDepth[i] = pDepth[j]
                    break
                }
                x &+= 1
                i &+= 1
            }
        }
    }

    @inline(__always)
    static func creaseWeightFast(_ i: UInt8, _ j: UInt8, _ dz: Float) -> Double {
        let ii = Int(i)
        let jj = Int(j)
        if jj == 0 || ii == jj || jj == earPart || ii == earPart || (ii >= tailPart && jj >= tailPart) { return 0 }
        if ii >= legPart && ii < tailPart && jj >= legPart && jj < tailPart && ((ii - legPart) & 3) == ((jj - legPart) & 3) {
            return 0
        }
        let d = Double(dz)
        if ii == yarnPart || jj == yarnPart { return Ease.ramp(d, 1.8, 4.6) * 0.88 }
        if ii >= legPart && ii < tipPart && jj == trunkPart { return Ease.ramp(d, 11.5, 16.5) * 0.62 }
        if ii >= tipPart && ii < tailPart && jj == trunkPart { return Ease.ramp(d, 8.5, 13.0) * 0.75 }
        return Ease.ramp(d, 4.2, 7.2) * 0.88
    }

    func paintRows(_ yStart: Int, _ yEnd: Int, _ gap: Int, _ gapW: Int, _ k: Float, _ nz: Float) {
        let pParts = parts
        let pDepth = depth
        let pPix = pixels
        let stride = w
        let dk = Double(k)
        let xMinLocal = xMin
        let xMaxLocal = xMax
        let trunkByte = UInt8(Self.trunkPart)
        let earByte = UInt8(Self.earPart)

        for row in yStart...yEnd {
            let qy = (Double(row) + 0.5) * dk - Double(Self.y0)
            let rowOff = row * stride
            var bp = pParts.advanced(by: rowOff + xMinLocal)
            var dp = pDepth.advanced(by: rowOff + xMinLocal)
            var ip = pPix.advanced(by: rowOff + xMinLocal)
            var qx = (Double(xMinLocal) + 0.5) * dk - Double(Self.x0)
            var x = xMinLocal
            while x <= xMaxLocal {
                let id = bp.pointee
                if id != 0 {
                    let zc = dp.pointee
                    let zl = (bp[-1] != 0 && fabsf(dp[-1] - zc) < 4.5) ? dp[-1] : zc
                    let zr = (bp[1] != 0 && fabsf(dp[1] - zc) < 4.5) ? dp[1] : zc
                    let zu = (bp[-stride] != 0 && fabsf(dp[-stride] - zc) < 4.5) ? dp[-stride] : zc
                    let zd = (bp[stride] != 0 && fabsf(dp[stride] - zc) < 4.5) ? dp[stride] : zc
                    let dzx = zr - zl
                    let dzy = zd - zu
                    let inv = 1.0 / sqrtf(dzx * dzx + dzy * dzy + nz * nz)
                    let shade = Double((0.24 * dzx + 0.62 * dzy + 0.74 * nz) * inv) - 0.58
                    var color = pigment(qx, qy, Double(zc), Int(id), shade)
                    if id != trunkByte && id != earByte {
                        let n1 = bp[gap]
                        let n2 = bp[-gap]
                        let n3 = bp[gapW]
                        let n4 = bp[-gapW]
                        if n1 != id || n2 != id || n3 != id || n4 != id {
                            var cw = 0.0
                            if n1 != id { let t = Self.creaseWeightFast(id, n1, zc - dp[gap]); if t > cw { cw = t } }
                            if n2 != id { let t = Self.creaseWeightFast(id, n2, zc - dp[-gap]); if t > cw { cw = t } }
                            if n3 != id { let t = Self.creaseWeightFast(id, n3, zc - dp[gapW]); if t > cw { cw = t } }
                            if n4 != id { let t = Self.creaseWeightFast(id, n4, zc - dp[-gapW]); if t > cw { cw = t } }
                            if cw > 0.02 { color = Self.blend(color, seam, cw) }
                        }
                    }
                    ip.pointee = color
                }
                x &+= 1
                qx += dk
                bp = bp.advanced(by: 1)
                dp = dp.advanced(by: 1)
                ip = ip.advanced(by: 1)
            }
        }
    }

    func paint(_ g: CGContext) {
        if xMin > xMax || yMin > yMax { return }
        soften()
        outline(border)
        let pad = radius + softD + 2
        dirtyX0 = xMin - pad
        dirtyX1 = xMax + pad
        dirtyY0 = yMin - pad
        dirtyY1 = yMax + pad

        let k: Float = 1.0 / Float(samples)
        let gap = max(1, Int((0.6 * Double(samples)).rounded(.toNearestOrEven)))
        let gapW = gap * w
        let nz: Float = 2.0 * k

        let spanY = yMax - yMin + 1
        let area = spanY * (xMax - xMin + 1)
        if area >= 24000 && ProcessInfo.processInfo.processorCount >= 4 && spanY >= 32 {
            let chunks = min(4, spanY / 16)
            let step = (spanY + chunks - 1) / chunks
            let yMinLocal = yMin
            let yMaxLocal = yMax
            DispatchQueue.concurrentPerform(iterations: chunks) { c in
                let ys = yMinLocal + c * step
                let ye = min(yMaxLocal, ys + step - 1)
                if ys <= ye {
                    self.paintRows(ys, ye, gap, gapW, k, nz)
                }
            }
        } else {
            paintRows(yMin, yMax, gap, gapW, k, nz)
        }

        // Snap tight dirty-rect to exact model-unit multiples of samples for bit-accurate mapping!
        let left = max(0, (xMin - radius - 2) / samples)
        let top = max(0, (yMin - radius - 2) / samples)
        let right = min(Self.modelWidth, (xMax + radius + 2 + samples) / samples)
        let bottom = min(Self.modelHeight, (yMax + radius + 2 + samples) / samples)
        let lx = left * samples
        let ly = top * samples
        let bw = (right - left) * samples
        let bh = (bottom - top) * samples
        if bw <= 0 || bh <= 0 { return }

        // Pack the tight bw x bh sub-rect into an isolated Data buffer so the resulting CGImage
        // is completely immutable and free of stale pixels outside the crop bounds.
        let rowBytes = bw * 4
        var cropData = Data(count: rowBytes * bh)
        cropData.withUnsafeMutableBytes { rawOut in
            guard let dstBase = rawOut.baseAddress else { return }
            let srcBase = UnsafeRawPointer(pixels)
            for row in 0..<bh {
                let srcPtr = srcBase.advanced(by: ((ly + row) * w + lx) * 4)
                let dstPtr = dstBase.advanced(by: row * rowBytes)
                memcpy(dstPtr, srcPtr, rowBytes)
            }
        }

        guard let provider = CGDataProvider(data: cropData as CFData),
              let cgImage = CGImage(
                width: bw,
                height: bh,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: rowBytes,
                space: PixelBuffer.colorSpace,
                bitmapInfo: PixelBuffer.bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return
        }

        let destRect = CGRect(
            x: CGFloat(left - Self.x0),
            y: CGFloat(top - Self.y0),
            width: CGFloat(right - left),
            height: CGFloat(bottom - top)
        )
        g.drawImageTopLeft(cgImage, in: destRect)
    }
}
