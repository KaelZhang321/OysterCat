import Foundation
import CoreGraphics
import AppKit

/// Cozy storybook CoreGraphics renderer for OysterCat 2.0:
/// - 13 hand-crafted interactive furniture pieces (split into back layer & foreground occlusion masks)
/// - 7 animated desktop events (mouse raid, moth/sunspot, mystery box, zoomies wave, rainstorm, stray visitor, focus gift)
/// - Thrown treats (dried fish, cat strip, kibble)
/// - Interactive desktop play tools (4-segment rope feather wand, laser pointer + trail, throw fish reticle, grooming brush)
/// - Sleek macOS rounded hover status card (light & dark mode)
enum WorldRenderer {
    // MARK: - Furniture Back Layer (drawn behind cats)

    static func drawFurnitureBack(_ g: CGContext, items: [PlacedFurniture], floorY: Double, time: Double) {
        let fy = CGFloat(floorY)
        for item in items {
            let cx = CGFloat(item.x)
            g.saveGState()
            switch item.kindId {
            case "food_bowl":
                drawFoodBowl(g, cx: cx, floorY: fy, fillLevel: item.fillLevel)
            case "auto_feeder":
                drawAutoFeeder(g, cx: cx, floorY: fy, fillLevel: item.fillLevel, time: time)
            case "water_fountain":
                drawWaterFountain(g, cx: cx, floorY: fy, time: time)
            case "cozy_bed":
                drawCozyBedBack(g, cx: cx, floorY: fy)
            case "cardboard_box":
                drawCardboardBoxBack(g, cx: cx, floorY: fy)
            case "scratch_post":
                drawScratchPost(g, cx: cx, floorY: fy, time: time)
            case "cat_tree":
                drawCatTree(g, cx: cx, floorY: fy, time: time)
            case "robot_vacuum":
                drawRobotVacuum(g, cx: cx, floorY: fy, dir: item.vacuumDir, time: time)
            case "fish_tank":
                drawFishTank(g, cx: cx, floorY: fy, time: time)
            case "radiator_sun":
                drawRadiatorSun(g, cx: cx, floorY: fy, time: time)
            case "litter_box":
                drawLitterBoxBack(g, cx: cx, floorY: fy, cleanLevel: item.cleanLevel, time: time)
            case "auto_litter":
                drawAutoLitterBack(g, cx: cx, floorY: fy, cleanLevel: item.cleanLevel, time: time)
            case "typing_desk":
                drawTypingDeskBack(g, cx: cx, floorY: fy, time: time)
            default:
                break
            }
            g.restoreGState()
        }
    }

    // MARK: - Furniture Foreground Occlusion Layer (drawn in front of cats)

    static func drawFurnitureFront(_ g: CGContext, items: [PlacedFurniture], floorY: Double, time: Double) {
        let fy = CGFloat(floorY)
        for item in items {
            let cx = CGFloat(item.x)
            g.saveGState()
            switch item.kindId {
            case "cardboard_box":
                drawCardboardBoxFront(g, cx: cx, floorY: fy)
            case "cozy_bed":
                drawCozyBedFront(g, cx: cx, floorY: fy)
            case "litter_box":
                drawLitterBoxFront(g, cx: cx, floorY: fy, cleanLevel: item.cleanLevel)
            case "auto_litter":
                drawAutoLitterFront(g, cx: cx, floorY: fy, cleanLevel: item.cleanLevel, time: time)
            case "typing_desk":
                drawTypingDeskFront(g, cx: cx, floorY: fy, time: time)
            default:
                break
            }
            g.restoreGState()
        }
    }

    // MARK: - Shared Helpers

    private static func drawGroundShadow(_ g: CGContext, cx: CGFloat, floorY: CGFloat, width: CGFloat, height: CGFloat = 10.0, alpha: Int = 46) {
        g.setFillColor(ARGBColor(a: alpha, r: 34, g: 24, b: 22).cgColor)
        g.fillEllipse(in: CGRect(x: cx - width * 0.5, y: floorY - height * 0.45, width: width, height: height))
    }

    private static let inkWarm = ARGBColor(a: 220, r: 62, g: 45, b: 38)
    private static let inkCool = ARGBColor(a: 215, r: 42, g: 48, b: 60)

    // MARK: - 1. food_bowl (64 x 34)

    private static func drawFoodBowl(_ g: CGContext, cx: CGFloat, floorY: CGFloat, fillLevel: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 66, height: 11, alpha: 42)
        let fillFrac = CGFloat(Ease.limit(fillLevel / 100.0))

        // Back interior rim
        let rimRect = CGRect(x: cx - 26, y: floorY - 24, width: 52, height: 12)
        g.setFillColor(ARGBColor(rgb: 0xd9c2ac).cgColor)
        g.fillEllipse(in: rimRect)

        // Visible crunchy kibble mound proportional to fillLevel
        if fillFrac > 0.04 {
            let moundH = 4.0 + 10.5 * fillFrac
            let moundW = 24.0 + 18.0 * fillFrac
            let mound = CGMutablePath()
            mound.move(to: CGPoint(x: cx - moundW * 0.5, y: floorY - 17))
            mound.addQuadCurve(
                to: CGPoint(x: cx + moundW * 0.5, y: floorY - 17),
                control: CGPoint(x: cx, y: floorY - 17 - moundH * 1.65)
            )
            mound.closeSubpath()
            g.setFillColor(ARGBColor(rgb: 0x8f562e).cgColor)
            g.addPath(mound)
            g.fillPath()

            // Individual crunchy kibble pebbles
            let pebbles: [(CGFloat, CGFloat)] = [
                (-11, -18), (-6, -21), (0, -23), (6, -21), (11, -18),
                (-8, -17), (-2, -19), (4, -19), (8, -17), (0, -17)
            ]
            let showCount = max(2, Int(Double(pebbles.count) * Double(fillFrac)))
            for i in 0..<showCount {
                let (dx, dyBase) = pebbles[i]
                let dy = dyBase * (0.65 + 0.35 * fillFrac) - 6.0 * (1.0 - fillFrac)
                let col = (i % 2 == 0) ? ARGBColor(rgb: 0xa66638) : ARGBColor(rgb: 0x73411e)
                g.setFillColor(col.cgColor)
                g.fillEllipse(in: CGRect(x: cx + dx - 3.0, y: floorY + dy - 2.4, width: 6.0, height: 4.8))
            }
        }

        // Warm cream ceramic bowl body (trapezoid with curved bottom)
        let bowl = CGMutablePath()
        bowl.move(to: CGPoint(x: cx - 26, y: floorY - 18))
        bowl.addLine(to: CGPoint(x: cx - 30, y: floorY - 3))
        bowl.addQuadCurve(to: CGPoint(x: cx + 30, y: floorY - 3), control: CGPoint(x: cx, y: floorY + 3))
        bowl.addLine(to: CGPoint(x: cx + 26, y: floorY - 18))
        bowl.addQuadCurve(to: CGPoint(x: cx - 26, y: floorY - 18), control: CGPoint(x: cx, y: floorY - 13))
        bowl.closeSubpath()

        g.setFillColor(ARGBColor(rgb: 0xfff5e6).cgColor)
        g.setStrokeColor(inkWarm.cgColor)
        g.setLineWidth(1.5)
        g.addPath(bowl)
        g.drawPath(using: .fillStroke)

        // Terracotta accent stripe & cute paw emblem
        g.setStrokeColor(ARGBColor(rgb: 0xd96b43).cgColor)
        g.setLineWidth(2.6)
        g.move(to: CGPoint(x: cx - 26.5, y: floorY - 14.5))
        g.addQuadCurve(to: CGPoint(x: cx + 26.5, y: floorY - 14.5), control: CGPoint(x: cx, y: floorY - 10.2))
        g.strokePath()

        g.setFillColor(ARGBColor(rgb: 0xd96b43).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 3.2, y: floorY - 8.5, width: 6.4, height: 4.8))
        for td: CGFloat in [-3.4, 0, 3.4] {
            g.fillEllipse(in: CGRect(x: cx + td - 1.3, y: floorY - 10.6 - (td == 0 ? 1.0 : 0.0), width: 2.6, height: 2.4))
        }
    }

    // MARK: - 2. auto_feeder (76 x 84)

    private static func drawAutoFeeder(_ g: CGContext, cx: CGFloat, floorY: CGFloat, fillLevel: Double, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 78, height: 12, alpha: 46)
        let fillFrac = CGFloat(Ease.limit(fillLevel / 100.0))

        // Main sleek matte-white body
        let bodyRect = CGRect(x: cx - 26, y: floorY - 78, width: 52, height: 68)
        g.fillRoundedRect(bodyRect, radius: 11, color: ARGBColor(rgb: 0xf7f8f5))
        g.strokeRoundedRect(bodyRect, radius: 11, color: inkCool, lineWidth: 1.5)

        // Sage green top lid
        let lidRect = CGRect(x: cx - 28, y: floorY - 83, width: 56, height: 12)
        g.fillRoundedRect(lidRect, radius: 6, color: ARGBColor(rgb: 0x6ea88c))
        g.strokeRoundedRect(lidRect, radius: 6, color: inkCool, lineWidth: 1.4)

        // Translucent hopper window showing kibble level
        let winRect = CGRect(x: cx - 17, y: floorY - 64, width: 34, height: 32)
        g.fillRoundedRect(winRect, radius: 6, color: ARGBColor(a: 200, r: 222, g: 232, b: 234))
        if fillFrac > 0.02 {
            let h = winRect.height * fillFrac
            let kibbleRect = CGRect(x: winRect.minX + 1.5, y: winRect.maxY - h, width: winRect.width - 3.0, height: h)
            g.fillRoundedRect(kibbleRect, radius: 4, color: ARGBColor(rgb: 0x9c5e31))
        }
        g.strokeRoundedRect(winRect, radius: 6, color: ARGBColor(rgb: 0x8ea1a8), lineWidth: 1.2)

        // Smart LED status ring (gentle green pulse if filled, amber warning if low)
        let pulse = 0.65 + 0.35 * sin(time * 3.0)
        let ledCol = fillLevel > 25
            ? ARGBColor(a: Int(255 * pulse), r: 58, g: 214, b: 138)
            : ARGBColor(a: Int(255 * pulse), r: 245, g: 162, b: 48)
        g.setFillColor(ledCol.cgColor)
        g.fillEllipse(in: CGRect(x: cx - 4.0, y: floorY - 26.5, width: 8.0, height: 8.0))

        // Stainless dispenser tray at front bottom
        let trayRect = CGRect(x: cx - 34, y: floorY - 14, width: 68, height: 14)
        g.fillRoundedRect(trayRect, radius: 6, color: ARGBColor(rgb: 0xdce3ea))
        g.strokeRoundedRect(trayRect, radius: 6, color: inkCool, lineWidth: 1.4)
        g.setFillColor(ARGBColor(rgb: 0x8f562e).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 14, y: floorY - 13, width: 28, height: 7))
    }

    // MARK: - 3. water_fountain (68 x 56)

    private static func drawWaterFountain(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 70, height: 11, alpha: 42)

        // Ceramic pastel-blue basin body
        let baseRect = CGRect(x: cx - 30, y: floorY - 30, width: 60, height: 30)
        g.fillRoundedRect(baseRect, radius: 12, color: ARGBColor(rgb: 0xe3f3fa))
        g.strokeRoundedRect(baseRect, radius: 12, color: ARGBColor(rgb: 0x45738a), lineWidth: 1.5)

        // Water pool top ellipse
        let poolRect = CGRect(x: cx - 26, y: floorY - 34, width: 52, height: 14)
        g.setFillColor(ARGBColor(rgb: 0x7fd4f5).cgColor)
        g.fillEllipse(in: poolRect)
        g.setStrokeColor(ARGBColor(rgb: 0x45738a).cgColor)
        g.setLineWidth(1.3)
        g.strokeEllipse(in: poolRect)

        // Concentric animated water ripples
        for k in 0..<2 {
            let u = Ease.fraction(time * 0.7 + Double(k) * 0.5)
            let rw = CGFloat(10.0 + u * 34.0)
            let rh = rw * 0.25
            let a = Int((1.0 - u) * 195.0)
            g.setStrokeColor(ARGBColor(a: a, r: 235, g: 252, b: 255).cgColor)
            g.setLineWidth(1.2)
            g.strokeEllipse(in: CGRect(x: cx - rw * 0.5, y: floorY - 27 - rh * 0.5, width: rw, height: rh))
        }

        // Cute ceramic flower spout rising from center
        let spout = CGRect(x: cx - 5, y: floorY - 50, width: 10, height: 22)
        g.fillRoundedRect(spout, radius: 4, color: ARGBColor(rgb: 0xffffff))
        g.strokeRoundedRect(spout, radius: 4, color: ARGBColor(rgb: 0x45738a), lineWidth: 1.2)
        g.setFillColor(ARGBColor(rgb: 0xffd25a).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 6.5, y: floorY - 54, width: 13, height: 8))

        // Animated sparkling dual water stream arcs
        let shimmer = CGFloat(sin(time * 9.0) * 0.8)
        g.setStrokeColor(ARGBColor(a: 215, r: 162, g: 236, b: 255).cgColor)
        g.setLineWidth(2.2)
        g.setLineCap(.round)
        for sign: CGFloat in [-1, 1] {
            g.move(to: CGPoint(x: cx + sign * 4.5, y: floorY - 50))
            g.addQuadCurve(
                to: CGPoint(x: cx + sign * 15.0, y: floorY - 27),
                control: CGPoint(x: cx + sign * (13.0 + shimmer), y: floorY - 46)
            )
        }
        g.strokePath()
    }

    // MARK: - 4. cozy_bed (96 x 42, split back + front lip)

    private static func drawCozyBedBack(_ g: CGContext, cx: CGFloat, floorY: CGFloat) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 100, height: 14, alpha: 48)

        // Tall plush back bolster wall
        let backBolster = CGRect(x: cx - 46, y: floorY - 40, width: 92, height: 38)
        g.fillRoundedRect(backBolster, radius: 19, color: ARGBColor(rgb: 0xf2b591))
        g.strokeRoundedRect(backBolster, radius: 19, color: inkWarm, lineWidth: 1.5)

        // Soft quilted cream inner pillow nest
        let innerNest = CGRect(x: cx - 36, y: floorY - 29, width: 72, height: 24)
        g.setFillColor(ARGBColor(rgb: 0xfff5e4).cgColor)
        g.fillEllipse(in: innerNest)
        g.setStrokeColor(ARGBColor(a: 110, r: 214, g: 155, b: 120).cgColor)
        g.setLineWidth(1.1)
        g.strokeEllipse(in: innerNest)
    }

    private static func drawCozyBedFront(_ g: CGContext, cx: CGFloat, floorY: CGFloat) {
        // Plush curved front bolster lip that gently overlaps sleeping cats
        let frontLip = CGMutablePath()
        frontLip.move(to: CGPoint(x: cx - 45, y: floorY - 19))
        frontLip.addQuadCurve(to: CGPoint(x: cx + 45, y: floorY - 19), control: CGPoint(x: cx, y: floorY - 9))
        frontLip.addCurve(
            to: CGPoint(x: cx + 38, y: floorY),
            control1: CGPoint(x: cx + 46, y: floorY - 7),
            control2: CGPoint(x: cx + 43, y: floorY)
        )
        frontLip.addQuadCurve(to: CGPoint(x: cx - 38, y: floorY), control: CGPoint(x: cx, y: floorY + 3))
        frontLip.addCurve(
            to: CGPoint(x: cx - 45, y: floorY - 19),
            control1: CGPoint(x: cx - 43, y: floorY),
            control2: CGPoint(x: cx - 46, y: floorY - 7)
        )
        frontLip.closeSubpath()

        g.setFillColor(ARGBColor(rgb: 0xf5c09e).cgColor)
        g.setStrokeColor(inkWarm.cgColor)
        g.setLineWidth(1.5)
        g.addPath(frontLip)
        g.drawPath(using: .fillStroke)

        // Soft highlight sheen along front cushion edge
        g.setStrokeColor(ARGBColor(a: 130, r: 255, g: 242, b: 228).cgColor)
        g.setLineWidth(2.0)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: cx - 32, y: floorY - 11))
        g.addQuadCurve(to: CGPoint(x: cx + 32, y: floorY - 11), control: CGPoint(x: cx, y: floorY - 6))
        g.strokePath()
    }

    // MARK: - 5. cardboard_box (94 x 64, split back + front occlusion wall)

    private static func drawCardboardBoxBack(_ g: CGContext, cx: CGFloat, floorY: CGFloat) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 96, height: 13, alpha: 48)

        // Back open cardboard flap angled upward
        let backFlap = CGMutablePath()
        backFlap.move(to: CGPoint(x: cx - 40, y: floorY - 46))
        backFlap.addLine(to: CGPoint(x: cx - 34, y: floorY - 62))
        backFlap.addLine(to: CGPoint(x: cx + 34, y: floorY - 62))
        backFlap.addLine(to: CGPoint(x: cx + 40, y: floorY - 46))
        backFlap.closeSubpath()
        g.setFillColor(ARGBColor(rgb: 0xc2905b).cgColor)
        g.setStrokeColor(inkWarm.cgColor)
        g.setLineWidth(1.4)
        g.addPath(backFlap)
        g.drawPath(using: .fillStroke)

        // Dark cozy cardboard interior cavity
        let interior = CGRect(x: cx - 40, y: floorY - 46, width: 80, height: 44)
        g.fillRoundedRect(interior, radius: 3, color: ARGBColor(rgb: 0x8a5f38))
    }

    private static func drawCardboardBoxFront(_ g: CGContext, cx: CGFloat, floorY: CGFloat) {
        // Left & right flared side flaps
        for sign: CGFloat in [-1, 1] {
            let flap = CGMutablePath()
            flap.move(to: CGPoint(x: cx + sign * 40, y: floorY - 46))
            flap.addLine(to: CGPoint(x: cx + sign * 49, y: floorY - 37))
            flap.addLine(to: CGPoint(x: cx + sign * 47, y: floorY - 26))
            flap.addLine(to: CGPoint(x: cx + sign * 40, y: floorY - 34))
            flap.closeSubpath()
            g.setFillColor(ARGBColor(rgb: 0xd9a870).cgColor)
            g.setStrokeColor(inkWarm.cgColor)
            g.setLineWidth(1.3)
            g.addPath(flap)
            g.drawPath(using: .fillStroke)
        }

        // Front cardboard wall (occludes lower cat body so cat visibly peeks out!)
        let frontWall = CGRect(x: cx - 40, y: floorY - 42, width: 80, height: 42)
        g.fillRoundedRect(frontWall, radius: 3, color: ARGBColor(rgb: 0xdba86e))
        g.strokeRoundedRect(frontWall, radius: 3, color: inkWarm, lineWidth: 1.5)

        // Corrugated top rim highlight
        g.fillRoundedRect(CGRect(x: cx - 40, y: floorY - 43, width: 80, height: 3.5), radius: 1.5, color: ARGBColor(rgb: 0xebd1a7))

        // Packing tape strip down center
        g.setFillColor(ARGBColor(a: 155, r: 235, g: 210, b: 162).cgColor)
        g.fill(CGRect(x: cx - 7, y: floorY - 41, width: 14, height: 18))

        // Cute white shipping label + tiny paw print stamp
        let labelRect = CGRect(x: cx + 10, y: floorY - 28, width: 22, height: 14)
        g.fillRoundedRect(labelRect, radius: 2, color: ARGBColor(rgb: 0xfffaf0))
        g.strokeRoundedRect(labelRect, radius: 2, color: ARGBColor(rgb: 0xa67c52), lineWidth: 0.8)
        g.setFillColor(ARGBColor(rgb: 0x705844).cgColor)
        g.fill(CGRect(x: labelRect.minX + 3, y: labelRect.minY + 3.5, width: 15, height: 1.6))
        g.fill(CGRect(x: labelRect.minX + 3, y: labelRect.minY + 7.0, width: 11, height: 1.6))

        // Cute paw stamp on left side
        g.setFillColor(ARGBColor(a: 145, r: 120, g: 76, b: 42).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 26, y: floorY - 20, width: 8, height: 6))
        for dx: CGFloat in [-4, 0, 4] {
            g.fillEllipse(in: CGRect(x: cx - 22 + dx - 1.5, y: floorY - 23.5, width: 3, height: 3))
        }
    }

    // MARK: - 6. scratch_post (58 x 96)

    private static func drawScratchPost(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 62, height: 11, alpha: 44)

        // Warm oak base board
        let base = CGRect(x: cx - 27, y: floorY - 12, width: 54, height: 12)
        g.fillRoundedRect(base, radius: 5, color: ARGBColor(rgb: 0xc98f55))
        g.strokeRoundedRect(base, radius: 5, color: inkWarm, lineWidth: 1.5)

        // Sisal-wrapped scratching pillar
        let pillar = CGRect(x: cx - 10, y: floorY - 86, width: 20, height: 75)
        g.fillRoundedRect(pillar, radius: 4, color: ARGBColor(rgb: 0xe3c391))
        g.strokeRoundedRect(pillar, radius: 4, color: inkWarm, lineWidth: 1.4)

        // Diagonal woven sisal rope texture
        g.setStrokeColor(ARGBColor(a: 150, r: 168, g: 124, b: 74).cgColor)
        g.setLineWidth(1.25)
        var y = floorY - 82
        while y < floorY - 14 {
            g.move(to: CGPoint(x: cx - 9, y: y))
            g.addLine(to: CGPoint(x: cx + 9, y: y + 4.5))
            y += 6.5
        }
        g.strokePath()

        // Plush cream top cap
        let cap = CGRect(x: cx - 17, y: floorY - 95, width: 34, height: 11)
        g.fillRoundedRect(cap, radius: 5.5, color: ARGBColor(rgb: 0xfff1dc))
        g.strokeRoundedRect(cap, radius: 5.5, color: inkWarm, lineWidth: 1.4)

        // Swaying dangling pom-pom toy on elastic cord
        let swing = CGFloat(sin(time * 2.4) * 5.5)
        let topAnchor = CGPoint(x: cx + 14, y: floorY - 86)
        let pomPos = CGPoint(x: cx + 21 + swing, y: floorY - 62 + abs(swing) * 0.25)
        g.setStrokeColor(ARGBColor(rgb: 0x8f6b4b).cgColor)
        g.setLineWidth(1.2)
        g.move(to: topAnchor)
        g.addQuadCurve(to: pomPos, control: CGPoint(x: cx + 18 + swing * 0.4, y: floorY - 73))
        g.strokePath()

        g.setFillColor(ARGBColor(rgb: 0xf2798f).cgColor)
        g.setStrokeColor(inkWarm.cgColor)
        g.setLineWidth(1.1)
        g.fillEllipse(in: CGRect(x: pomPos.x - 5.5, y: pomPos.y - 5.5, width: 11, height: 11))
        g.strokeEllipse(in: CGRect(x: pomPos.x - 5.5, y: pomPos.y - 5.5, width: 11, height: 11))
    }

    // MARK: - 7. cat_tree (124 x 158, perchHeight: 112)

    private static func drawCatTree(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 126, height: 15, alpha: 50)

        let woodCol = ARGBColor(rgb: 0xc99159)
        let sisalCol = ARGBColor(rgb: 0xe3c494)
        let plushCol = ARGBColor(rgb: 0xfff3e0)

        // Base wooden slab
        g.fillRoundedRect(CGRect(x: cx - 58, y: floorY - 12, width: 116, height: 12), radius: 5, color: woodCol)
        g.strokeRoundedRect(CGRect(x: cx - 58, y: floorY - 12, width: 116, height: 12), radius: 5, color: inkWarm, lineWidth: 1.5)

        // Lower left & right sisal posts
        for px in [cx - 34, cx + 26] {
            let pRect = CGRect(x: px - 7, y: floorY - 64, width: 14, height: 53)
            g.fillRoundedRect(pRect, radius: 3, color: sisalCol)
            g.strokeRoundedRect(pRect, radius: 3, color: inkWarm, lineWidth: 1.3)
        }

        // Mid-tier condo cube (left) + stepping shelf (right)
        let condo = CGRect(x: cx - 52, y: floorY - 92, width: 48, height: 34)
        g.fillRoundedRect(condo, radius: 7, color: woodCol)
        g.strokeRoundedRect(condo, radius: 7, color: inkWarm, lineWidth: 1.4)
        // Dark cozy arch doorway in condo
        let door = CGRect(x: cx - 40, y: floorY - 82, width: 24, height: 24)
        g.fillRoundedRect(door, radius: 10, color: ARGBColor(rgb: 0x5c3c24))

        // Mid shelf plank
        let midShelf = CGRect(x: cx - 54, y: floorY - 62, width: 108, height: 10)
        g.fillRoundedRect(midShelf, radius: 4, color: woodCol)
        g.strokeRoundedRect(midShelf, radius: 4, color: inkWarm, lineWidth: 1.4)

        // Upper central sisal post up to top lookout platform (perchHeight = 112)
        let upperPost = CGRect(x: cx - 8, y: floorY - 112, width: 16, height: 52)
        g.fillRoundedRect(upperPost, radius: 3, color: sisalCol)
        g.strokeRoundedRect(upperPost, radius: 3, color: inkWarm, lineWidth: 1.3)

        // Woven sisal lines on upper post
        g.setStrokeColor(ARGBColor(a: 140, r: 168, g: 124, b: 74).cgColor)
        g.setLineWidth(1.1)
        var sy = floorY - 108
        while sy < floorY - 64 {
            g.move(to: CGPoint(x: cx - 7, y: sy))
            g.addLine(to: CGPoint(x: cx + 7, y: sy + 3.5))
            sy += 6.0
        }
        g.strokePath()

        // Top plush lookout perch platform (surface right at floorY - 112!)
        let topBed = CGRect(x: cx - 44, y: floorY - 122, width: 88, height: 14)
        g.fillRoundedRect(topBed, radius: 7, color: plushCol)
        g.strokeRoundedRect(topBed, radius: 7, color: inkWarm, lineWidth: 1.5)
        // Little decorative wooden crest rail at back of top perch
        g.fillRoundedRect(CGRect(x: cx - 36, y: floorY - 130, width: 72, height: 9), radius: 4.5, color: woodCol)
        g.strokeRoundedRect(CGRect(x: cx - 36, y: floorY - 130, width: 72, height: 9), radius: 4.5, color: inkWarm, lineWidth: 1.3)

        // Gently swaying hanging plush ball under top perch
        let sway = CGFloat(sin(time * 2.1 + 0.6) * 4.5)
        let ballPt = CGPoint(x: cx + 32 + sway, y: floorY - 88)
        g.setStrokeColor(ARGBColor(rgb: 0x8f6b4b).cgColor)
        g.setLineWidth(1.1)
        g.move(to: CGPoint(x: cx + 30, y: floorY - 108))
        g.addLine(to: ballPt)
        g.strokePath()
        g.setFillColor(ARGBColor(rgb: 0xffd166).cgColor)
        g.setStrokeColor(inkWarm.cgColor)
        g.setLineWidth(1.0)
        g.fillEllipse(in: CGRect(x: ballPt.x - 5, y: ballPt.y - 5, width: 10, height: 10))
        g.strokeEllipse(in: CGRect(x: ballPt.x - 5, y: ballPt.y - 5, width: 10, height: 10))
    }

    // MARK: - 8. robot_vacuum (88 x 28, perchHeight: 20)

    private static func drawRobotVacuum(_ g: CGContext, cx: CGFloat, floorY: CGFloat, dir: Double, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 92, height: 10, alpha: 52)
        let facing: CGFloat = dir >= 0 ? 1.0 : -1.0

        // Small wheels tucked underneath
        g.setFillColor(ARGBColor(rgb: 0x1c2029).cgColor)
        g.fillRoundedRect(CGRect(x: cx - 28, y: floorY - 6, width: 12, height: 6), radius: 3, color: ARGBColor(rgb: 0x1c2029))
        g.fillRoundedRect(CGRect(x: cx + 16, y: floorY - 6, width: 12, height: 6), radius: 3, color: ARGBColor(rgb: 0x1c2029))

        // Spinning side brush whisker at leading edge
        let brushSpin = CGFloat(sin(time * 18.0) * 4.5)
        let brushX = cx + facing * 42
        g.setStrokeColor(ARGBColor(a: 185, r: 90, g: 102, b: 122).cgColor)
        g.setLineWidth(1.4)
        g.move(to: CGPoint(x: brushX, y: floorY - 4))
        g.addLine(to: CGPoint(x: brushX + facing * 7, y: floorY - 2 + brushSpin * 0.35))
        g.move(to: CGPoint(x: brushX, y: floorY - 4))
        g.addLine(to: CGPoint(x: brushX + facing * 6, y: floorY - 5 - brushSpin * 0.35))
        g.strokePath()

        // Main low-profile disc chassis (top deck sits at floorY - 20!)
        let bodyRect = CGRect(x: cx - 42, y: floorY - 22, width: 84, height: 18)
        g.fillRoundedRect(bodyRect, radius: 9, color: ARGBColor(rgb: 0x2f3542))
        g.strokeRoundedRect(bodyRect, radius: 9, color: ARGBColor(rgb: 0x161921), lineWidth: 1.5)

        // Brushed metallic silver top deck plate
        let topPlate = CGRect(x: cx - 35, y: floorY - 22, width: 70, height: 8)
        g.fillRoundedRect(topPlate, radius: 4, color: ARGBColor(rgb: 0x576175))

        // Bumper strip + glowing cyan-emerald power LED
        let pulse = 0.65 + 0.35 * sin(time * 4.0)
        g.setFillColor(ARGBColor(a: Int(245 * pulse), r: 41, g: 242, b: 210).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 4, y: floorY - 19, width: 8, height: 4.5))
        g.fillRoundedRect(CGRect(x: cx + facing * 30 - 3, y: floorY - 15, width: 6, height: 3), radius: 1.5, color: ARGBColor(rgb: 0x38d9a9))
    }

    // MARK: - 9. fish_tank (98 x 76)

    private static func drawFishTank(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 102, height: 12, alpha: 46)

        let tankRect = CGRect(x: cx - 47, y: floorY - 72, width: 94, height: 64)

        // Aqua water interior
        g.fillRoundedRect(tankRect, radius: 6, color: ARGBColor(a: 215, r: 162, g: 230, b: 245))

        // Sandy pebble floor inside tank
        let sandRect = CGRect(x: tankRect.minX + 2, y: tankRect.maxY - 12, width: tankRect.width - 4, height: 10)
        g.fillRoundedRect(sandRect, radius: 3, color: ARGBColor(rgb: 0xe8cf9c))

        // Swaying aquatic plants
        let plantSway = CGFloat(sin(time * 2.2) * 3.0)
        g.setStrokeColor(ARGBColor(rgb: 0x4ca66b).cgColor)
        g.setLineWidth(2.6)
        g.setLineCap(.round)
        let plants: [(CGFloat, CGFloat)] = [(cx - 32.0, 26.0), (cx - 25.0, 19.0), (cx + 30.0, 24.0)]
        for (px, h) in plants {
            g.move(to: CGPoint(x: px, y: tankRect.maxY - 9))
            g.addQuadCurve(
                to: CGPoint(x: px + plantSway, y: tankRect.maxY - 9 - h),
                control: CGPoint(x: px - plantSway * 0.7, y: tankRect.maxY - 9 - h * 0.5)
            )
        }
        g.strokePath()

        // Rising tiny air bubbles
        g.setStrokeColor(ARGBColor(a: 200, r: 240, g: 252, b: 255).cgColor)
        g.setLineWidth(1.0)
        for k in 0..<3 {
            let u = Ease.fraction(time * 0.48 + Double(k) * 0.34)
            let bx = cx - 26 + CGFloat(k) * 4.0 + CGFloat(sin(u * 8.0) * 2.0)
            let by = tankRect.maxY - 14 - CGFloat(u * 44.0)
            let r = CGFloat(1.6 + u * 1.4)
            g.strokeEllipse(in: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2))
        }

        // 2 Animated Swimming Goldfish!
        drawGoldfish(
            g,
            x: cx + CGFloat(sin(time * 0.95) * 24.0),
            y: floorY - 48 + CGFloat(cos(time * 1.6) * 5.0),
            facingRight: cos(time * 0.95) >= 0,
            color: ARGBColor(rgb: 0xff8235),
            tailPhase: time * 9.5,
            scale: 1.0
        )
        drawGoldfish(
            g,
            x: cx + CGFloat(cos(time * 0.78 + 1.4) * 22.0),
            y: floorY - 30 + CGFloat(sin(time * 1.4) * 4.5),
            facingRight: -sin(time * 0.78 + 1.4) >= 0,
            color: ARGBColor(rgb: 0xffba42),
            tailPhase: time * 8.2 + 1.2,
            scale: 0.85
        )

        // Diagonal glossy glass highlight reflection
        g.setStrokeColor(ARGBColor(a: 120, r: 255, g: 255, b: 255).cgColor)
        g.setLineWidth(4.0)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: tankRect.minX + 10, y: tankRect.minY + 18))
        g.addLine(to: CGPoint(x: tankRect.minX + 22, y: tankRect.minY + 6))
        g.strokePath()

        // Oak aquarium base & top lid frame
        g.strokeRoundedRect(tankRect, radius: 6, color: ARGBColor(rgb: 0x4f7a8a), lineWidth: 1.5)
        g.fillRoundedRect(CGRect(x: cx - 49, y: floorY - 9, width: 98, height: 9), radius: 3, color: ARGBColor(rgb: 0x9e6c42))
        g.strokeRoundedRect(CGRect(x: cx - 49, y: floorY - 9, width: 98, height: 9), radius: 3, color: inkWarm, lineWidth: 1.4)
        g.fillRoundedRect(CGRect(x: cx - 49, y: floorY - 76, width: 98, height: 7), radius: 3, color: ARGBColor(rgb: 0x9e6c42))
        g.strokeRoundedRect(CGRect(x: cx - 49, y: floorY - 76, width: 98, height: 7), radius: 3, color: inkWarm, lineWidth: 1.4)
    }

    private static func drawGoldfish(_ g: CGContext, x: CGFloat, y: CGFloat, facingRight: Bool, color: ARGBColor, tailPhase: Double, scale: CGFloat) {
        g.saveGState()
        g.translateBy(x: x, y: y)
        g.scaleBy(x: facingRight ? scale : -scale, y: scale)
        let wag = CGFloat(sin(tailPhase) * 2.2)

        // Flowing goldfish tail fin
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -5.5, y: 0))
        tail.addLine(to: CGPoint(x: -11.5, y: -4.2 + wag))
        tail.addLine(to: CGPoint(x: -9.5, y: wag * 0.4))
        tail.addLine(to: CGPoint(x: -11.5, y: 4.2 + wag))
        tail.closeSubpath()
        g.setFillColor(color.withAlpha(220).cgColor)
        g.addPath(tail)
        g.fillPath()

        // Plump goldfish body
        g.setFillColor(color.cgColor)
        g.fillEllipse(in: CGRect(x: -6.5, y: -4.0, width: 13.0, height: 8.0))
        // Tiny eye
        g.setFillColor(ARGBColor(rgb: 0x1c1a24).cgColor)
        g.fillEllipse(in: CGRect(x: 2.8, y: -1.6, width: 2.0, height: 2.0))
        g.restoreGState()
    }

    // MARK: - 10. radiator_sun (108 x 30, perchHeight: 4)

    private static func drawRadiatorSun(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        // Diagonal warm golden sunlight shaft streaming from upper-left onto the mat!
        let beamAlpha = Int(44.0 + 12.0 * sin(time * 1.1))
        let beam = CGMutablePath()
        beam.move(to: CGPoint(x: cx - 102, y: floorY - 145))
        beam.addLine(to: CGPoint(x: cx - 18, y: floorY - 145))
        beam.addLine(to: CGPoint(x: cx + 52, y: floorY - 6))
        beam.addLine(to: CGPoint(x: cx - 48, y: floorY - 6))
        beam.closeSubpath()
        g.setFillColor(ARGBColor(a: beamAlpha, r: 255, g: 220, b: 112).cgColor)
        g.addPath(beam)
        g.fillPath()

        // Gently drifting golden dust motes inside the sunbeam
        for k in 0..<5 {
            let u = Ease.fraction(time * 0.14 + Double(k) * 0.21)
            let mx = cx - 45 + CGFloat(k) * 18.0 + CGFloat(sin(time * 1.3 + Double(k) * 1.7) * 8.0)
            let my = floorY - 22 - CGFloat(u * 95.0)
            let ma = Int(Ease.window(u, 0.0, 0.2, 0.8, 1.0) * 155.0)
            g.setFillColor(ARGBColor(a: ma, r: 255, g: 244, b: 196).cgColor)
            g.fillEllipse(in: CGRect(x: mx - 1.8, y: my - 1.8, width: 3.6, height: 3.6))
        }

        // Cozy quilted warm sun-mat on floor
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 110, height: 12, alpha: 36)
        let matRect = CGRect(x: cx - 53, y: floorY - 15, width: 106, height: 15)
        g.fillRoundedRect(matRect, radius: 7.5, color: ARGBColor(rgb: 0xffdfa0))
        g.strokeRoundedRect(matRect, radius: 7.5, color: ARGBColor(rgb: 0xc28a40), lineWidth: 1.4)

        // Quilted stitching diamonds
        g.setStrokeColor(ARGBColor(a: 120, r: 204, g: 144, b: 64).cgColor)
        g.setLineWidth(1.0)
        for dx: CGFloat in [-30, -10, 10, 30] {
            g.move(to: CGPoint(x: cx + dx, y: floorY - 13))
            g.addLine(to: CGPoint(x: cx + dx + 5, y: floorY - 7.5))
            g.addLine(to: CGPoint(x: cx + dx, y: floorY - 2))
            g.addLine(to: CGPoint(x: cx + dx - 5, y: floorY - 7.5))
            g.closePath()
        }
        g.strokePath()
    }

    // MARK: - 11. litter_box (86 x 54, split back + front)

    private static func drawLitterBoxBack(_ g: CGContext, cx: CGFloat, floorY: CGFloat, cleanLevel: Double, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 88, height: 12, alpha: 44)

        // Hooded pastel mint back shell
        let hood = CGRect(x: cx - 42, y: floorY - 52, width: 84, height: 52)
        g.fillRoundedRect(hood, radius: 16, color: ARGBColor(rgb: 0x9cd1c4))
        g.strokeRoundedRect(hood, radius: 16, color: inkCool, lineWidth: 1.5)

        // Dark interior cave opening & sandy litter bed
        let opening = CGRect(x: cx - 28, y: floorY - 40, width: 56, height: 34)
        g.fillRoundedRect(opening, radius: 14, color: ARGBColor(rgb: 0x5d7c75))
        let sand = CGRect(x: cx - 26, y: floorY - 16, width: 52, height: 10)
        g.fillRoundedRect(sand, radius: 4, color: ARGBColor(rgb: 0xe2d2b5))

        // Subtle smell wave when cleanLevel < 45
        if cleanLevel < 45 {
            let sway = CGFloat(sin(time * 3.0) * 3.0)
            g.setStrokeColor(ARGBColor(a: 150, r: 156, g: 178, b: 92).cgColor)
            g.setLineWidth(1.6)
            g.setLineCap(.round)
            for dx: CGFloat in [-10, 6] {
                g.move(to: CGPoint(x: cx + dx, y: floorY - 56))
                g.addQuadCurve(to: CGPoint(x: cx + dx + sway, y: floorY - 72), control: CGPoint(x: cx + dx - sway, y: floorY - 64))
            }
            g.strokePath()
        }
    }

    private static func drawLitterBoxFront(_ g: CGContext, cx: CGFloat, floorY: CGFloat, cleanLevel: Double) {
        // Front lower cream tray rim
        let tray = CGRect(x: cx - 43, y: floorY - 15, width: 86, height: 15)
        g.fillRoundedRect(tray, radius: 6, color: ARGBColor(rgb: 0xf7f5ed))
        g.strokeRoundedRect(tray, radius: 6, color: inkCool, lineWidth: 1.5)

        // Cleanliness tiny indicator dot
        let dotCol = cleanLevel > 50 ? ARGBColor(rgb: 0x4bc48a) : ARGBColor(rgb: 0xe68a3e)
        g.setFillColor(dotCol.cgColor)
        g.fillEllipse(in: CGRect(x: cx + 28, y: floorY - 10, width: 6, height: 6))
    }

    // MARK: - 12. auto_litter (92 x 74, split back + front)

    private static func drawAutoLitterBack(_ g: CGContext, cx: CGFloat, floorY: CGFloat, cleanLevel: Double, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 92, height: 13, alpha: 48)

        // Futuristic rounded white-and-teal smart pod globe
        let dome = CGRect(x: cx - 43, y: floorY - 72, width: 86, height: 68)
        g.fillRoundedRect(dome, radius: 32, color: ARGBColor(rgb: 0xf4f7fa))
        g.strokeRoundedRect(dome, radius: 32, color: inkCool, lineWidth: 1.5)

        // Circular rotating drum entrance cavity
        let hole = CGRect(x: cx - 25, y: floorY - 56, width: 50, height: 42)
        g.setFillColor(ARGBColor(rgb: 0x3b4d5e).cgColor)
        g.fillEllipse(in: hole)
        g.setStrokeColor(ARGBColor(rgb: 0x45c4c4).cgColor)
        g.setLineWidth(2.2)
        g.strokeEllipse(in: hole)

        // Inner sand bed
        g.setFillColor(ARGBColor(rgb: 0xdccdb3).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 18, y: floorY - 24, width: 36, height: 10))

        // Gentle cyan status halo pulse at crown
        let pulse = 0.6 + 0.4 * sin(time * 3.0)
        g.setFillColor(ARGBColor(a: Int(230 * pulse), r: 52, g: 224, b: 218).cgColor)
        g.fillRoundedRect(CGRect(x: cx - 12, y: floorY - 67, width: 24, height: 4), radius: 2, color: ARGBColor(a: Int(230 * pulse), r: 52, g: 224, b: 218))
    }

    private static func drawAutoLitterFront(_ g: CGContext, cx: CGFloat, floorY: CGFloat, cleanLevel: Double, time: Double) {
        // Futuristic lower front step & waste drawer bezel
        let base = CGRect(x: cx - 44, y: floorY - 17, width: 88, height: 17)
        g.fillRoundedRect(base, radius: 7, color: ARGBColor(rgb: 0xe6edf2))
        g.strokeRoundedRect(base, radius: 7, color: inkCool, lineWidth: 1.5)

        // Mini LED progress strip showing cleanLevel
        let barBg = CGRect(x: cx - 20, y: floorY - 10, width: 40, height: 4.5)
        g.fillRoundedRect(barBg, radius: 2.2, color: ARGBColor(rgb: 0xc2cfd9))
        let w = barBg.width * CGFloat(Ease.limit(cleanLevel / 100.0))
        let glow = 0.75 + 0.25 * sin(time * 2.5)
        g.fillRoundedRect(CGRect(x: barBg.minX, y: barBg.minY, width: w, height: barBg.height), radius: 2.2, color: ARGBColor(a: Int(255 * glow), r: 44, g: 204, b: 196))
    }

    // MARK: - 13. typing_desk (102 x 64, perchHeight: 22, KuroCat homage!)

    private static func drawTypingDeskBack(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        drawGroundShadow(g, cx: cx, floorY: floorY, width: 106, height: 12, alpha: 48)
        // Soft ambient RGB desk back-glow behind the seated typing cat
        let pulse = 0.5 + 0.5 * sin(time * 2.4)
        g.setFillColor(ARGBColor(a: Int(26 + 18 * pulse), r: 58, g: 222, b: 235).cgColor)
        g.fillEllipse(in: CGRect(x: cx - 48, y: floorY - 56, width: 96, height: 34))
    }

    private static func drawTypingDeskFront(_ g: CGContext, cx: CGFloat, floorY: CGFloat, time: Double) {
        // Walnut desk legs
        let legCol = ARGBColor(rgb: 0x5c3e2a)
        g.fillRoundedRect(CGRect(x: cx - 46, y: floorY - 26, width: 8, height: 26), radius: 2, color: legCol)
        g.strokeRoundedRect(CGRect(x: cx - 46, y: floorY - 26, width: 8, height: 26), radius: 2, color: inkWarm, lineWidth: 1.2)
        g.fillRoundedRect(CGRect(x: cx + 38, y: floorY - 26, width: 8, height: 26), radius: 2, color: legCol)
        g.strokeRoundedRect(CGRect(x: cx + 38, y: floorY - 26, width: 8, height: 26), radius: 2, color: inkWarm, lineWidth: 1.2)

        // Desk tabletop slab
        let topSlab = CGRect(x: cx - 51, y: floorY - 34, width: 102, height: 12)
        g.fillRoundedRect(topSlab, radius: 4, color: ARGBColor(rgb: 0x8f6240))
        g.strokeRoundedRect(topSlab, radius: 4, color: inkWarm, lineWidth: 1.4)

        // Dark charcoal deskmat
        g.fillRoundedRect(CGRect(x: cx - 40, y: floorY - 34, width: 76, height: 6), radius: 2, color: ARGBColor(rgb: 0x262b38))

        // Mini mechanical keyboard with animated glowing cyan/violet/amber keys!
        let kbRect = CGRect(x: cx - 32, y: floorY - 38, width: 50, height: 10)
        g.fillRoundedRect(kbRect, radius: 2.5, color: ARGBColor(rgb: 0x1a1f2b))
        g.strokeRoundedRect(kbRect, radius: 2.5, color: ARGBColor(rgb: 0x3b455e), lineWidth: 1.0)

        let activeKey = Int(floor(time * 9.0)) % 9
        for i in 0..<9 {
            let kx = kbRect.minX + 3.0 + CGFloat(i) * 5.0
            let isLit = (i == activeKey) || ((i + 4) % 9 == activeKey)
            let col: ARGBColor
            if isLit {
                col = (i % 2 == 0) ? ARGBColor(rgb: 0x38f2e8) : ARGBColor(rgb: 0xffb84d)
            } else {
                col = ARGBColor(rgb: 0x455069)
            }
            g.fillRoundedRect(CGRect(x: kx, y: kbRect.minY + 2.0, width: 3.8, height: 2.6), radius: 0.7, color: col)
            g.fillRoundedRect(CGRect(x: kx, y: kbRect.minY + 5.4, width: 3.8, height: 2.4), radius: 0.7, color: isLit ? col : ARGBColor(rgb: 0x384157))
        }

        // Mini glowing mouse
        let mouseRect = CGRect(x: cx + 23, y: floorY - 36, width: 10, height: 7)
        g.fillRoundedRect(mouseRect, radius: 3.5, color: ARGBColor(rgb: 0x2a3142))
        g.setFillColor(ARGBColor(rgb: 0x38f2e8).cgColor)
        g.fillEllipse(in: CGRect(x: cx + 27, y: floorY - 35, width: 2.2, height: 2.2))

        // Tiny steaming coffee mug on right corner
        let mug = CGRect(x: cx + 37, y: floorY - 43, width: 9, height: 10)
        g.fillRoundedRect(mug, radius: 2, color: ARGBColor(rgb: 0xfff3de))
        g.strokeRoundedRect(mug, radius: 2, color: inkWarm, lineWidth: 1.1)
        let steam = CGFloat(sin(time * 3.5) * 1.8)
        g.setStrokeColor(ARGBColor(a: 130, r: 255, g: 255, b: 255).cgColor)
        g.setLineWidth(1.2)
        g.move(to: CGPoint(x: cx + 41.5, y: floorY - 45))
        g.addQuadCurve(to: CGPoint(x: cx + 41.5 + steam, y: floorY - 53), control: CGPoint(x: cx + 41.5 - steam, y: floorY - 49))
        g.strokePath()
    }

    // MARK: - Active Desktop Events (7 kinds)

    static func drawActiveEvent(_ g: CGContext, event: ActiveDesktopEvent, bounds: CGRect, floorY: Double, time: Double) {
        let ex = CGFloat(event.x)
        let ey = CGFloat(floorY - event.y)
        let fy = CGFloat(floorY)

        g.saveGState()
        switch event.kind {
        case .mouseRaid:
            drawMouseRaid(g, x: ex, y: ey, vx: event.vx, time: time)
        case .mothSpot:
            drawMothSpot(g, x: ex, y: ey, time: time)
        case .mysteryBox:
            drawMysteryBox(g, x: ex, floorY: fy, time: time)
        case .zoomiesWave:
            drawZoomiesWave(g, bounds: bounds, floorY: fy, time: time)
        case .rainStorm:
            drawRainStorm(g, bounds: bounds, floorY: fy, time: time)
        case .strayVisitor:
            drawStrayVisitor(g, x: ex, floorY: fy, skinId: event.straySkinId, name: event.strayName, bond: event.strayBond, time: time)
        case .focusGift:
            drawFocusGift(g, x: ex, floorY: fy, time: time)
        }
        g.restoreGState()
    }

    private static func drawMouseRaid(_ g: CGContext, x: CGFloat, y: CGFloat, vx: Double, time: Double) {
        let dir: CGFloat = vx >= 0 ? 1.0 : -1.0
        let scurry = CGFloat(abs(sin(time * 24.0)) * 1.6)
        let tailWag = CGFloat(sin(time * 16.0) * 4.5)

        drawGroundShadow(g, cx: x, floorY: y, width: 28, height: 6, alpha: 42)
        g.saveGState()
        g.translateBy(x: x, y: y - 7.5 - scurry)
        g.scaleBy(x: dir, y: 1.0)

        // Twitching pink wavy tail
        g.setStrokeColor(ARGBColor(rgb: 0xf29ca8).cgColor)
        g.setLineWidth(1.8)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: -10, y: 2))
        g.addCurve(
            to: CGPoint(x: -24, y: -2 + tailWag),
            control1: CGPoint(x: -16, y: 5 - tailWag * 0.6),
            control2: CGPoint(x: -20, y: -4 + tailWag * 0.7)
        )
        g.strokePath()

        // Cute plump gray mouse body
        let body = CGRect(x: -12, y: -6, width: 23, height: 13)
        g.setFillColor(ARGBColor(rgb: 0x8e93a1).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0x454954).cgColor)
        g.setLineWidth(1.3)
        g.fillEllipse(in: body)
        g.strokeEllipse(in: body)

        // Round gray ear with pink inner
        g.setFillColor(ARGBColor(rgb: 0x7d8291).cgColor)
        g.fillEllipse(in: CGRect(x: 0.5, y: -11.5, width: 8.5, height: 8.5))
        g.strokeEllipse(in: CGRect(x: 0.5, y: -11.5, width: 8.5, height: 8.5))
        g.setFillColor(ARGBColor(rgb: 0xf7b2be).cgColor)
        g.fillEllipse(in: CGRect(x: 2.3, y: -9.8, width: 5.0, height: 5.0))

        // Tiny dark bead eye & pink nose
        g.setFillColor(ARGBColor(rgb: 0x1a1c24).cgColor)
        g.fillEllipse(in: CGRect(x: 6.2, y: -2.5, width: 2.4, height: 2.4))
        g.setFillColor(ARGBColor(rgb: 0xf78c9f).cgColor)
        g.fillEllipse(in: CGRect(x: 10.2, y: -0.5, width: 3.2, height: 2.8))

        // Scurrying tiny feet
        let step = CGFloat(sin(time * 24.0) * 2.5)
        g.setFillColor(ARGBColor(rgb: 0xf29ca8).cgColor)
        g.fillEllipse(in: CGRect(x: -7 + step, y: 5.5, width: 4.5, height: 2.6))
        g.fillEllipse(in: CGRect(x: 3 - step, y: 5.5, width: 4.5, height: 2.6))
        g.restoreGState()
    }

    private static func drawMothSpot(_ g: CGContext, x: CGFloat, y: CGFloat, time: Double) {
        let flutter = CGFloat(sin(time * 26.0))
        let pulse = 0.72 + 0.28 * sin(time * 5.0)

        // Glowing warm fairy/sunspot halo
        g.setFillColor(ARGBColor(a: Int(65 * pulse), r: 255, g: 238, b: 148).cgColor)
        g.fillEllipse(in: CGRect(x: x - 18, y: y - 18, width: 36, height: 36))
        g.setFillColor(ARGBColor(a: Int(130 * pulse), r: 255, g: 248, b: 196).cgColor)
        g.fillEllipse(in: CGRect(x: x - 10, y: y - 10, width: 20, height: 20))

        // Flapping pastel moth wings
        let wingScaleY = max(0.32, abs(flutter))
        g.saveGState()
        g.translateBy(x: x, y: y)
        for sign: CGFloat in [-1, 1] {
            g.saveGState()
            g.scaleBy(x: sign, y: wingScaleY)
            g.setFillColor(ARGBColor(a: 235, r: 255, g: 245, b: 215).cgColor)
            g.setStrokeColor(ARGBColor(a: 185, r: 196, g: 158, b: 86).cgColor)
            g.setLineWidth(1.0)
            let wing = CGRect(x: 1, y: -9, width: 11, height: 10)
            g.fillEllipse(in: wing)
            g.strokeEllipse(in: wing)
            g.restoreGState()
        }
        g.setFillColor(ARGBColor(rgb: 0x8f7248).cgColor)
        g.fillEllipse(in: CGRect(x: -2.0, y: -4.5, width: 4.0, height: 9.0))
        g.restoreGState()
    }

    private static func drawMysteryBox(_ g: CGContext, x: CGFloat, floorY: CGFloat, time: Double) {
        drawGroundShadow(g, cx: x, floorY: floorY, width: 52, height: 10, alpha: 46)
        let wiggle = CGFloat(sin(time * 8.5) * 0.085)
        let hop = CGFloat(max(0.0, sin(time * 4.2)) * 3.5)

        g.saveGState()
        g.translateBy(x: x, y: floorY - 22 - hop)
        g.rotate(by: wiggle)

        let box = CGRect(x: -21, y: -18, width: 42, height: 36)
        g.fillRoundedRect(box, radius: 5, color: ARGBColor(rgb: 0xe3b174))
        g.strokeRoundedRect(box, radius: 5, color: inkWarm, lineWidth: 1.5)

        // Festive crimson gift ribbon
        g.setFillColor(ARGBColor(rgb: 0xe0485a).cgColor)
        g.fill(CGRect(x: -4, y: -18, width: 8, height: 36))
        g.fill(CGRect(x: -21, y: -4, width: 42, height: 8))

        // Cute ribbon bow on top
        g.setStrokeColor(ARGBColor(rgb: 0x992030).cgColor)
        g.setLineWidth(1.1)
        g.fillEllipse(in: CGRect(x: -11, y: -25, width: 11, height: 8))
        g.strokeEllipse(in: CGRect(x: -11, y: -25, width: 11, height: 8))
        g.fillEllipse(in: CGRect(x: 0, y: -25, width: 11, height: 8))
        g.strokeEllipse(in: CGRect(x: 0, y: -25, width: 11, height: 8))
        g.restoreGState()

        // Floating golden "?" badge
        let qY = floorY - 58 + CGFloat(sin(time * 3.8) * 3.0)
        g.fillRoundedRect(CGRect(x: x - 11, y: qY - 11, width: 22, height: 22), radius: 11, color: ARGBColor(rgb: 0xffd24d))
        g.strokeRoundedRect(CGRect(x: x - 11, y: qY - 11, width: 22, height: 22), radius: 11, color: ARGBColor(rgb: 0x9c6210), lineWidth: 1.3)
        g.drawTextTopLeft("?", in: CGRect(x: x - 11, y: qY - 11, width: 22, height: 22), fontSize: 13, weight: .bold, color: ARGBColor(rgb: 0x5c3606), align: .center)
    }

    private static func drawZoomiesWave(_ g: CGContext, bounds: CGRect, floorY: CGFloat, time: Double) {
        // Playful pastel wind streaks & speeding star sparks across the Home Strip
        g.setLineCap(.round)
        for k in 0..<7 {
            let speed = 320.0 + Double(k % 3) * 110.0
            let span = max(400.0, Double(bounds.width) + 180.0)
            let sx = CGFloat(bounds.maxX) - CGFloat((time * speed + Double(k) * 145.0).truncatingRemainder(dividingBy: span))
            let sy = floorY - CGFloat(24.0 + Double(k) * 16.0)
            let len = CGFloat(42.0 + Double(k % 3) * 24.0)
            g.setStrokeColor(ARGBColor(a: 115, r: 255, g: 215, b: 120).cgColor)
            g.setLineWidth(2.2)
            g.move(to: CGPoint(x: sx, y: sy))
            g.addLine(to: CGPoint(x: sx + len, y: sy))
            g.strokePath()
        }
    }

    private static func drawRainStorm(_ g: CGContext, bounds: CGRect, floorY: CGFloat, time: Double) {
        // Atmospheric soft slanted rain streaks
        g.setStrokeColor(ARGBColor(a: 125, r: 168, g: 212, b: 248).cgColor)
        g.setLineWidth(1.4)
        g.setLineCap(.round)
        let w = max(200.0, Double(bounds.width))
        let h = max(140.0, Double(floorY - bounds.minY))
        for k in 0..<28 {
            let phase = Ease.fraction(time * 1.45 + Double(k) * 0.137)
            let rx = CGFloat(bounds.minX) + CGFloat(((Double(k) * 79.3).truncatingRemainder(dividingBy: w)))
            let ry = CGFloat(bounds.minY) + CGFloat(phase * h)
            g.move(to: CGPoint(x: rx, y: ry))
            g.addLine(to: CGPoint(x: rx - 7.5, y: ry + 18.0))
        }
        g.strokePath()

        // Soft puddle ripples along floorY
        for k in 0..<5 {
            let u = Ease.fraction(time * 0.9 + Double(k) * 0.23)
            let px = CGFloat(bounds.minX) + CGFloat(w * (0.12 + Double(k) * 0.19))
            let r = CGFloat(5.0 + u * 16.0)
            g.setStrokeColor(ARGBColor(a: Int((1.0 - u) * 120.0), r: 185, g: 224, b: 255).cgColor)
            g.setLineWidth(1.1)
            g.strokeEllipse(in: CGRect(x: px - r, y: floorY - r * 0.24, width: r * 2.0, height: r * 0.48))
        }
    }

    private static func drawStrayVisitor(_ g: CGContext, x: CGFloat, floorY: CGFloat, skinId: String, name: String, bond: Double, time: Double) {
        let coatIdx = Catalog.skin(id: skinId).coatIndex
        let baseRGB = Cat.furs[max(0, min(Cat.furs.count - 1, coatIdx))]
        let irisRGB = Cat.irises[max(0, min(Cat.irises.count - 1, coatIdx))]
        let bob = CGFloat(sin(time * 2.4) * 1.4)

        drawGroundShadow(g, cx: x, floorY: floorY, width: 52, height: 10, alpha: 46)

        // Warm welcoming visitor spotlight ring
        let glowA = Int(45 + 25 * sin(time * 3.0))
        g.setFillColor(ARGBColor(a: glowA, r: 255, g: 208, b: 145).cgColor)
        g.fillEllipse(in: CGRect(x: x - 30, y: floorY - 8, width: 60, height: 16))

        // Cute storybook sitting stray kitten illustration
        let bodyCol = ARGBColor(rgb: baseRGB)
        let outlineCol = ARGBColor(rgb: 0x3b3138)

        // Curled tail
        g.setStrokeColor(bodyCol.cgColor)
        g.setLineWidth(6.5)
        g.setLineCap(.round)
        g.move(to: CGPoint(x: x + 12, y: floorY - 8))
        g.addQuadCurve(to: CGPoint(x: x + 24, y: floorY - 22 + bob), control: CGPoint(x: x + 26, y: floorY - 8))
        g.strokePath()

        // Plump sitting body
        let bodyRect = CGRect(x: x - 16, y: floorY - 30, width: 32, height: 28)
        g.setFillColor(bodyCol.cgColor)
        g.setStrokeColor(outlineCol.cgColor)
        g.setLineWidth(1.5)
        g.fillEllipse(in: bodyRect)
        g.strokeEllipse(in: bodyRect)

        // Head & pointed ears
        let hy = floorY - 40 + bob
        for sign: CGFloat in [-1, 1] {
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: x + sign * 4, y: hy - 8))
            ear.addLine(to: CGPoint(x: x + sign * 13, y: hy - 20))
            ear.addLine(to: CGPoint(x: x + sign * 14, y: hy - 4))
            ear.closeSubpath()
            g.setFillColor(bodyCol.cgColor)
            g.addPath(ear)
            g.drawPath(using: .fillStroke)
        }
        let headRect = CGRect(x: x - 15, y: hy - 12, width: 30, height: 24)
        g.fillEllipse(in: headRect)
        g.strokeEllipse(in: headRect)

        // Sparkling eyes & cute nose
        g.setFillColor(ARGBColor(rgb: irisRGB).cgColor)
        g.fillEllipse(in: CGRect(x: x - 8, y: hy - 3, width: 4.8, height: 5.2))
        g.fillEllipse(in: CGRect(x: x + 3.2, y: hy - 3, width: 4.8, height: 5.2))
        g.setFillColor(ARGBColor(rgb: 0x1a1721).cgColor)
        g.fillEllipse(in: CGRect(x: x - 6.6, y: hy - 1.8, width: 2.2, height: 3.0))
        g.fillEllipse(in: CGRect(x: x + 4.6, y: hy - 1.8, width: 2.2, height: 3.0))
        g.setFillColor(ARGBColor(rgb: 0xf799a4).cgColor)
        g.fillEllipse(in: CGRect(x: x - 1.6, y: hy + 2.2, width: 3.2, height: 2.2))

        // Floating visitor name & heart bond pill
        let tagRect = CGRect(x: x - 44, y: hy - 42, width: 88, height: 20)
        g.fillRoundedRect(tagRect, radius: 10, color: ARGBColor(a: 235, r: 255, g: 248, b: 242))
        g.strokeRoundedRect(tagRect, radius: 10, color: ARGBColor(rgb: 0xe67e96), lineWidth: 1.2)
        let pct = Int(Ease.bound(bond, 0, 100))
        g.drawTextTopLeft("🐾 \(name) \(pct)%", in: tagRect, fontSize: 10, weight: .semibold, color: ARGBColor(rgb: 0x5c3240), align: .center)
    }

    private static func drawFocusGift(_ g: CGContext, x: CGFloat, floorY: CGFloat, time: Double) {
        let bob = CGFloat(sin(time * 3.0) * 4.0)
        let pulse = 0.65 + 0.35 * sin(time * 4.0)
        drawGroundShadow(g, cx: x, floorY: floorY, width: 48, height: 9, alpha: 42)

        // Warm golden aura
        g.setFillColor(ARGBColor(a: Int(75 * pulse), r: 255, g: 215, b: 95).cgColor)
        g.fillEllipse(in: CGRect(x: x - 28, y: floorY - 46 + bob, width: 56, height: 48))

        // Cream & gold gift box
        let rect = CGRect(x: x - 18, y: floorY - 38 + bob, width: 36, height: 32)
        g.fillRoundedRect(rect, radius: 6, color: ARGBColor(rgb: 0xfff7e2))
        g.strokeRoundedRect(rect, radius: 6, color: ARGBColor(rgb: 0xc28722), lineWidth: 1.5)
        g.setFillColor(ARGBColor(rgb: 0xf5b942).cgColor)
        g.fill(CGRect(x: x - 3.5, y: rect.minY, width: 7, height: rect.height))
        g.fill(CGRect(x: rect.minX, y: rect.midY - 3.5, width: rect.width, height: 7))

        // Twinkling star on top
        Cat.drawStar(g, x, rect.minY - 8, 7.5, ARGBColor(rgb: 0xffd54f), ARGBColor(rgb: 0xb87a14))
    }

    // MARK: - Thrown Treats

    static func drawThrownTreats(_ g: CGContext, treats: [ThrownTreat], floorY: Double) {
        let fy = CGFloat(floorY)
        for treat in treats where !treat.eaten {
            let tx = CGFloat(treat.x)
            let ty = CGFloat(floorY - treat.y)
            let alt = max(0.0, treat.y)
            let shadowShrink = CGFloat(1.0 / (1.0 + alt * 0.015))
            drawGroundShadow(g, cx: tx, floorY: fy, width: 18 * shadowShrink, height: 5 * shadowShrink, alpha: Int(38 * shadowShrink))

            g.saveGState()
            g.translateBy(x: tx, y: ty - 5.0)
            switch treat.kind {
            case "strip":
                // Cute pink cat-strip tube with cream dollop
                g.rotate(by: -0.25)
                let tube = CGRect(x: -10, y: -3.5, width: 18, height: 7)
                g.fillRoundedRect(tube, radius: 2.5, color: ARGBColor(rgb: 0xff8fa3))
                g.strokeRoundedRect(tube, radius: 2.5, color: ARGBColor(rgb: 0xa63c52), lineWidth: 1.1)
                g.setFillColor(ARGBColor(rgb: 0xfff0d4).cgColor)
                g.fillEllipse(in: CGRect(x: 7, y: -3, width: 5.5, height: 5.5))
            case "kibble":
                // Roasted crunchy kibble nugget
                g.setFillColor(ARGBColor(rgb: 0x995c30).cgColor)
                g.setStrokeColor(ARGBColor(rgb: 0x5c3416).cgColor)
                g.setLineWidth(1.1)
                g.fillEllipse(in: CGRect(x: -5.5, y: -4.2, width: 11, height: 8.4))
                g.strokeEllipse(in: CGRect(x: -5.5, y: -4.2, width: 11, height: 8.4))
                g.setFillColor(ARGBColor(a: 150, r: 224, g: 162, b: 108).cgColor)
                g.fillEllipse(in: CGRect(x: -2.5, y: -2.5, width: 3.5, height: 2.2))
            default:
                // Crispy golden-tan dried fish (小鱼干)
                let fish = CGMutablePath()
                fish.move(to: CGPoint(x: 9, y: 0))
                fish.addQuadCurve(to: CGPoint(x: -6, y: 0), control: CGPoint(x: 2, y: -6.5))
                fish.addLine(to: CGPoint(x: -11, y: -4.2))
                fish.addLine(to: CGPoint(x: -9.2, y: 0))
                fish.addLine(to: CGPoint(x: -11, y: 4.2))
                fish.addLine(to: CGPoint(x: -6, y: 0))
                fish.addQuadCurve(to: CGPoint(x: 9, y: 0), control: CGPoint(x: 2, y: 6.5))
                fish.closeSubpath()
                g.setFillColor(ARGBColor(rgb: 0xe6ad5c).cgColor)
                g.setStrokeColor(ARGBColor(rgb: 0x85531a).cgColor)
                g.setLineWidth(1.2)
                g.addPath(fish)
                g.drawPath(using: .fillStroke)
                // Tiny eye & gill line
                g.setFillColor(ARGBColor(rgb: 0x3b240b).cgColor)
                g.fillEllipse(in: CGRect(x: 4.2, y: -1.6, width: 2.0, height: 2.0))
            }
            g.restoreGState()
        }
    }

    // MARK: - Interactive Desktop Play Tools

    static func drawPlayTool(
        _ g: CGContext,
        tool: DesktopPlayTool,
        cursor: CGPoint,
        trail: [CGPoint],
        ropePoints: [CGPoint],
        time: Double
    ) {
        switch tool {
        case .none:
            return
        case .featherWand:
            drawFeatherWand(g, cursor: cursor, ropePoints: ropePoints, time: time)
        case .laserPointer:
            drawLaserPointer(g, cursor: cursor, trail: trail, time: time)
        case .throwFish:
            drawThrowFishReticle(g, cursor: cursor, time: time)
        case .brush:
            drawGroomingBrush(g, cursor: cursor, time: time)
        }
    }

    private static func drawFeatherWand(_ g: CGContext, cursor: CGPoint, ropePoints: [CGPoint], time: Double) {
        g.saveGState()
        // Smooth 4-segment flexible rope (fallback to gentle pendulum curve if caller passes < 2 points)
        let pts: [CGPoint]
        if ropePoints.count >= 2 {
            pts = ropePoints
        } else {
            let sway = CGFloat(sin(time * 4.5) * 10.0)
            pts = [
                cursor,
                CGPoint(x: cursor.x + sway * 0.25, y: cursor.y + 18),
                CGPoint(x: cursor.x + sway * 0.55, y: cursor.y + 36),
                CGPoint(x: cursor.x + sway * 0.85, y: cursor.y + 52),
                CGPoint(x: cursor.x + sway, y: cursor.y + 66)
            ]
        }

        // Wooden wand handle extending diagonally up-right from cursor tip
        let tip = pts[0]
        let handleEnd = CGPoint(x: tip.x + 36, y: tip.y - 26)
        g.setStrokeColor(ARGBColor(rgb: 0x6b4226).cgColor)
        g.setLineWidth(5.2)
        g.setLineCap(.round)
        g.move(to: tip)
        g.addLine(to: handleEnd)
        g.strokePath()
        g.setStrokeColor(ARGBColor(rgb: 0xc98d55).cgColor)
        g.setLineWidth(3.0)
        g.move(to: tip)
        g.addLine(to: handleEnd)
        g.strokePath()

        // 4-segment flexible cotton string
        g.setStrokeColor(ARGBColor(a: 215, r: 245, g: 238, b: 224).cgColor)
        g.setLineWidth(1.8)
        g.setLineJoin(.round)
        g.move(to: pts[0])
        for p in pts.dropFirst() {
            g.addLine(to: p)
        }
        g.strokePath()

        // Vibrant fluttering feather cluster + tiny brass bell at the rope end
        let end = pts[pts.count - 1]
        let prev = pts[pts.count - 2]
        let dirAng = atan2(end.y - prev.y, end.x - prev.x) - CGFloat.pi * 0.5
        let flutter = CGFloat(sin(time * 12.0) * 0.14)

        g.translateBy(x: end.x, y: end.y)
        g.rotate(by: dirAng + flutter)

        let feathers: [(CGFloat, ARGBColor, CGFloat)] = [
            (-0.42, ARGBColor(rgb: 0x38c9c4), 17.0),
            (0.0,   ARGBColor(rgb: 0xff6b81), 21.0),
            (0.42,  ARGBColor(rgb: 0xffcf56), 16.5)
        ]
        for (ang, col, len) in feathers {
            g.saveGState()
            g.rotate(by: ang)
            let fp = CGMutablePath()
            fp.move(to: .zero)
            fp.addQuadCurve(to: CGPoint(x: 0, y: len), control: CGPoint(x: -5.5, y: len * 0.55))
            fp.addQuadCurve(to: .zero, control: CGPoint(x: 5.5, y: len * 0.55))
            fp.closeSubpath()
            g.setFillColor(col.cgColor)
            g.addPath(fp)
            g.fillPath()
            g.setStrokeColor(ARGBColor(a: 150, r: 255, g: 255, b: 255).cgColor)
            g.setLineWidth(0.9)
            g.move(to: .zero)
            g.addLine(to: CGPoint(x: 0, y: len * 0.85))
            g.strokePath()
            g.restoreGState()
        }

        // Tiny gold bell cap
        g.setFillColor(ARGBColor(rgb: 0xf5b942).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0x8f5b12).cgColor)
        g.setLineWidth(1.0)
        g.fillEllipse(in: CGRect(x: -3.2, y: -3.2, width: 6.4, height: 6.4))
        g.strokeEllipse(in: CGRect(x: -3.2, y: -3.2, width: 6.4, height: 6.4))
        g.restoreGState()
    }

    private static func drawLaserPointer(_ g: CGContext, cursor: CGPoint, trail: [CGPoint], time: Double) {
        g.saveGState()
        g.setLineCap(.round)

        // Glowing fading crimson trail
        if trail.count >= 2 {
            let total = Double(trail.count - 1)
            for i in 1..<trail.count {
                let frac = Double(i) / total
                g.setStrokeColor(ARGBColor(a: Int(frac * 155.0), r: 255, g: 45, b: 68).cgColor)
                g.setLineWidth(CGFloat(1.2 + frac * 4.5))
                g.move(to: trail[i - 1])
                g.addLine(to: trail[i])
                g.strokePath()
            }
        }

        // Intense multi-ring glowing red laser dot
        let pulse = CGFloat(1.0 + 0.14 * sin(time * 22.0))
        g.setFillColor(ARGBColor(a: 55, r: 255, g: 30, b: 56).cgColor)
        g.fillEllipse(in: CGRect(x: cursor.x - 13 * pulse, y: cursor.y - 13 * pulse, width: 26 * pulse, height: 26 * pulse))
        g.setFillColor(ARGBColor(a: 155, r: 255, g: 45, b: 68).cgColor)
        g.fillEllipse(in: CGRect(x: cursor.x - 6.5 * pulse, y: cursor.y - 6.5 * pulse, width: 13 * pulse, height: 13 * pulse))
        g.setFillColor(ARGBColor(a: 250, r: 255, g: 220, b: 224).cgColor)
        g.fillEllipse(in: CGRect(x: cursor.x - 2.6, y: cursor.y - 2.6, width: 5.2, height: 5.2))
        g.restoreGState()
    }

    private static func drawThrowFishReticle(_ g: CGContext, cursor: CGPoint, time: Double) {
        let bob = CGFloat(sin(time * 4.2) * 2.0)
        g.saveGState()
        g.translateBy(x: cursor.x, y: cursor.y + bob)
        g.setStrokeColor(ARGBColor(a: 165, r: 235, g: 165, b: 64).cgColor)
        g.setLineWidth(1.5)
        g.setLineDash(phase: CGFloat(time * 14.0), lengths: [4, 4])
        g.strokeEllipse(in: CGRect(x: -14, y: -14, width: 28, height: 28))
        g.setLineDash(phase: 0, lengths: [])

        // Mini fish icon inside reticle
        g.setFillColor(ARGBColor(rgb: 0xe6ad5c).cgColor)
        g.setStrokeColor(ARGBColor(rgb: 0x7d4c14).cgColor)
        g.setLineWidth(1.1)
        g.fillEllipse(in: CGRect(x: -5, y: -3.5, width: 12, height: 7))
        g.strokeEllipse(in: CGRect(x: -5, y: -3.5, width: 12, height: 7))
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -5, y: 0))
        tail.addLine(to: CGPoint(x: -9.5, y: -3.5))
        tail.addLine(to: CGPoint(x: -9.5, y: 3.5))
        tail.closeSubpath()
        g.addPath(tail)
        g.drawPath(using: .fillStroke)
        g.restoreGState()
    }

    private static func drawGroomingBrush(_ g: CGContext, cursor: CGPoint, time: Double) {
        let tilt = CGFloat(-0.45 + sin(time * 5.0) * 0.08)
        g.saveGState()
        g.translateBy(x: cursor.x, y: cursor.y)
        g.rotate(by: tilt)

        // Wooden handle
        let handle = CGRect(x: 4, y: -3.5, width: 20, height: 7)
        g.fillRoundedRect(handle, radius: 3.5, color: ARGBColor(rgb: 0xc98c53))
        g.strokeRoundedRect(handle, radius: 3.5, color: inkWarm, lineWidth: 1.3)

        // Oval pastel bristle pad
        let pad = CGRect(x: -16, y: -9, width: 22, height: 18)
        g.fillRoundedRect(pad, radius: 8, color: ARGBColor(rgb: 0xf7b2c4))
        g.strokeRoundedRect(pad, radius: 8, color: inkWarm, lineWidth: 1.4)

        // Soft bristle dots
        g.setFillColor(ARGBColor(rgb: 0xfff5f8).cgColor)
        for row: CGFloat in [-4.5, 0, 4.5] {
            for col: CGFloat in [-11.5, -7.0, -2.5] {
                g.fillEllipse(in: CGRect(x: col - 1.1, y: row - 1.1, width: 2.2, height: 2.2))
            }
        }
        g.restoreGState()
    }

    // MARK: - Sleek Rounded Hover Mini Status Card

    static func drawHoverCard(_ g: CGContext, cat: CatModel, anchorTopLeft: CGPoint, alpha: Double, darkMode: Bool) {
        if alpha <= 0.01 { return }
        let a = Ease.limit(alpha)
        let cardW: CGFloat = 204.0
        let cardH: CGFloat = 122.0
        let rect = CGRect(x: anchorTopLeft.x, y: anchorTopLeft.y, width: cardW, height: cardH)

        g.saveGState()
        g.setAlpha(CGFloat(a))

        // Drop shadow
        g.fillRoundedRect(rect.offsetBy(dx: 0, dy: 4), radius: 14, color: ARGBColor(a: darkMode ? 115 : 42, r: 12, g: 14, b: 22))

        // Frosted card surface & crisp hairline border
        let bgCol = darkMode
            ? ARGBColor(a: 236, r: 28, g: 31, b: 40)
            : ARGBColor(a: 242, r: 255, g: 253, b: 249)
        let borderCol = darkMode
            ? ARGBColor(a: 95, r: 255, g: 255, b: 255)
            : ARGBColor(a: 52, r: 60, g: 52, b: 64)
        let titleCol = darkMode ? ARGBColor(rgb: 0xf5f6fa) : ARGBColor(rgb: 0x26212b)
        let subCol = darkMode ? ARGBColor(rgb: 0xa6aebf) : ARGBColor(rgb: 0x6b6373)

        g.fillRoundedRect(rect, radius: 14, color: bgCol)
        g.strokeRoundedRect(rect, radius: 14, color: borderCol, lineWidth: 1.0)

        let padX: CGFloat = 12.0
        var y = rect.minY + 10.0

        // Row 1: Cat name + Bond Lv badge
        g.drawTextTopLeft(
            cat.name,
            in: CGRect(x: rect.minX + padX, y: y, width: cardW - 76, height: 18),
            fontSize: 13.0,
            weight: .semibold,
            color: titleCol,
            align: .left
        )
        let lvRect = CGRect(x: rect.maxX - padX - 46, y: y + 1, width: 46, height: 16)
        g.fillRoundedRect(lvRect, radius: 8, color: darkMode ? ARGBColor(a: 70, r: 255, g: 196, b: 77) : ARGBColor(rgb: 0xfff0cc))
        g.drawTextTopLeft(
            "Lv.\(cat.stats.bondLevel)",
            in: lvRect,
            fontSize: 10.0,
            weight: .bold,
            color: darkMode ? ARGBColor(rgb: 0xffd56b) : ARGBColor(rgb: 0xb36c0e),
            align: .center
        )
        y += 22.0

        // Row 2: Personality tags pills (up to 2)
        var tagX = rect.minX + padX
        for tag in cat.personality.dominantTags.prefix(2) {
            let tw = max(36.0, g.measureText(tag, fontSize: 9.5, weight: .medium).width + 12.0)
            let pill = CGRect(x: tagX, y: y, width: min(tw, 90.0), height: 16.0)
            let pillBg = darkMode ? ARGBColor(a: 55, r: 120, g: 168, b: 255) : ARGBColor(rgb: 0xf0effc)
            let pillFg = darkMode ? ARGBColor(rgb: 0xb8d2ff) : ARGBColor(rgb: 0x574d8f)
            g.fillRoundedRect(pill, radius: 8, color: pillBg)
            g.drawTextTopLeft(tag, in: pill, fontSize: 9.5, weight: .medium, color: pillFg, align: .center)
            tagX += pill.width + 5.0
        }
        y += 21.0

        // Row 3: Current state indicator dot + Chinese label
        let dotCol = cat.isSick
            ? ARGBColor(rgb: 0xa770eb)
            : (cat.needs.lowestNeed < 30 ? ARGBColor(rgb: 0xf27059) : ARGBColor(rgb: 0x45c486))
        g.setFillColor(dotCol.cgColor)
        g.fillEllipse(in: CGRect(x: rect.minX + padX, y: y + 4, width: 6.5, height: 6.5))
        g.drawTextTopLeft(
            cat.state.chineseLabel,
            in: CGRect(x: rect.minX + padX + 11, y: y, width: cardW - padX * 2 - 12, height: 15),
            fontSize: 10.5,
            weight: .medium,
            color: subCol,
            align: .left
        )
        y += 20.0

        // Row 4..6: Hunger / Mood / Energy mini bars
        let bars: [(String, Double, ARGBColor)] = [
            ("饱食", cat.needs.hunger, ARGBColor(rgb: 0xf2994a)),
            ("心情", cat.needs.mood,   ARGBColor(rgb: 0xf26d91)),
            ("精力", cat.needs.energy, ARGBColor(rgb: 0x45c486))
        ]
        let trackBg = darkMode ? ARGBColor(a: 55, r: 255, g: 255, b: 255) : ARGBColor(a: 26, r: 45, g: 40, b: 56)
        let barX = rect.minX + padX + 30.0
        let barW = cardW - padX * 2 - 58.0

        for (label, val, col) in bars {
            let pct = Ease.limit(val / 100.0)
            g.drawTextTopLeft(label, in: CGRect(x: rect.minX + padX, y: y, width: 28, height: 13), fontSize: 9.5, weight: .medium, color: subCol, align: .left)
            let track = CGRect(x: barX, y: y + 3.5, width: barW, height: 6.0)
            g.fillRoundedRect(track, radius: 3.0, color: trackBg)
            if pct > 0.01 {
                g.fillRoundedRect(CGRect(x: track.minX, y: track.minY, width: max(6.0, track.width * CGFloat(pct)), height: track.height), radius: 3.0, color: col)
            }
            g.drawTextTopLeft("\(Int(val.rounded()))", in: CGRect(x: barX + barW + 4, y: y, width: 24, height: 13), fontSize: 9.5, weight: .semibold, color: titleCol, align: .right)
            y += 15.0
        }

        g.restoreGState()
    }
}
