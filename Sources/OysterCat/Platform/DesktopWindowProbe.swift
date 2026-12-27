import Foundation
import CoreGraphics
import AppKit

/// Metadata and top-left screen coordinates for a frontmost desktop window suitable for cat perching.
struct FrontmostWindowInfo: Equatable {
    let title: String
    let ownerName: String
    let topLeftFrame: CGRect
}

/// macOS desktop geometry helpers and front-to-back window visibility probe.
enum DesktopWindowProbe {
    private static let minimumPerchWindowWidth: CGFloat = 320.0
    private static let minimumPerchWindowHeight: CGFloat = 200.0
    private static let minimumPerchHeadroom: CGFloat = 90.0
    private static let minimumUncoveredPerchWidth: CGFloat = 140.0
    private static let minimumAlpha: Double = 0.8

    private static let ignoredSystemOwners: Set<String> = [
        "Window Server",
        "Dock",
        "Control Center",
        "Notification Center",
        "Spotlight",
        "SystemUIServer",
        "OysterCat"
    ]

    /// Height of the primary display (the screen owning AppKit/CG origin `(0, 0)`).
    static func primaryScreenHeight() -> CGFloat {
        if let primary = NSScreen.screens.first {
            return primary.frame.height
        }
        let cgBounds = CGDisplayBounds(CGMainDisplayID())
        if cgBounds.height > 0 {
            return cgBounds.height
        }
        return 900.0
    }

    /// Converts an AppKit bottom-left coordinate rectangle into top-left CoreGraphics screen coordinates.
    static func appKitRectToTopLeft(_ r: NSRect) -> CGRect {
        let h = primaryScreenHeight()
        return CGRect(
            x: r.origin.x,
            y: h - (r.origin.y + r.size.height),
            width: r.size.width,
            height: r.size.height
        )
    }

    /// Converts a top-left CoreGraphics screen rectangle into AppKit bottom-left coordinates.
    static func topLeftRectToAppKit(_ r: CGRect) -> NSRect {
        let h = primaryScreenHeight()
        return NSRect(
            x: r.origin.x,
            y: h - (r.origin.y + r.size.height),
            width: r.size.width,
            height: r.size.height
        )
    }

    /// Primary display work area in top-left coordinates (excludes macOS Menu Bar & Dock with 0px gap).
    static func mainWorkAreaTopLeft() -> CGRect {
        if let primary = NSScreen.screens.first ?? NSScreen.main {
            return appKitRectToTopLeft(primary.visibleFrame)
        }
        return CGRect(x: 0, y: 25, width: 1440, height: 805)
    }

    /// Bottom-aligned Home Strip rectangle anchored directly atop the macOS Dock (0px gap).
    static func homeStripTopLeft(height: CGFloat) -> CGRect {
        let work = mainWorkAreaTopLeft()
        let clampedHeight = max(1.0, min(height, work.height))
        return CGRect(
            x: work.minX,
            y: work.maxY - clampedHeight,
            width: work.width,
            height: clampedHeight
        )
    }

    /// Probes on-screen windows in front-to-back order to find the first normal-layer, opaque,
    /// sufficiently large non-OysterCat window whose top edge has >= 90pt headroom below the menu bar
    /// and is not occluded by another frontmost window above it.
    static func detectFrontmostPerchableWindow(excludingPID: pid_t) -> FrontmostWindowInfo? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        let workArea = mainWorkAreaTopLeft()
        var occludingRects: [CGRect] = []

        for info in rawList {
            guard let layer = intValue(info[kCGWindowLayer as String]), layer == 0 else {
                continue
            }

            let ownerPID = pidValue(info[kCGWindowOwnerPID as String])
            if ownerPID == excludingPID {
                continue
            }

            let alpha = doubleValue(info[kCGWindowAlpha as String]) ?? 1.0
            guard alpha > minimumAlpha else {
                continue
            }

            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  !bounds.isNull, !bounds.isInfinite, !bounds.isEmpty,
                  bounds.origin.x.isFinite, bounds.origin.y.isFinite,
                  bounds.width.isFinite, bounds.height.isFinite else {
                continue
            }

            let ownerName = (info[kCGWindowOwnerName as String] as? String) ?? ""
            if ignoredSystemOwners.contains(ownerName) {
                continue
            }

            // Record every opaque layer-0 window encountered in front-to-back order as a potential occluder.
            defer {
                if bounds.width >= 80 && bounds.height >= 40 {
                    occludingRects.append(bounds)
                }
            }

            guard bounds.width >= minimumPerchWindowWidth,
                  bounds.height >= minimumPerchWindowHeight else {
                continue
            }

            // Require >= 90pt vertical headroom below the menu bar and ensure top edge is inside work area.
            let headroomBelowMenuBar = bounds.minY - workArea.minY
            guard headroomBelowMenuBar >= minimumPerchHeadroom,
                  bounds.minY <= workArea.maxY - 40.0 else {
                continue
            }

            // Ensure a meaningful horizontal portion of the top edge lies within the primary work area.
            let visibleMinX = max(bounds.minX, workArea.minX)
            let visibleMaxX = min(bounds.maxX, workArea.maxX)
            let visibleWidth = visibleMaxX - visibleMinX
            guard visibleWidth >= minimumUncoveredPerchWidth else {
                continue
            }

            // Verify that frontmost windows above this candidate do not cover its top perch edge or headroom.
            if isTopPerchCovered(
                minX: visibleMinX,
                maxX: visibleMaxX,
                topY: bounds.minY,
                menuBarBottomY: workArea.minY,
                by: occludingRects
            ) {
                continue
            }

            let title = (info[kCGWindowName as String] as? String) ?? ""
            return FrontmostWindowInfo(
                title: title,
                ownerName: ownerName,
                topLeftFrame: bounds
            )
        }

        return nil
    }

    // MARK: - Occlusion & Parsing Helpers

    private static func isTopPerchCovered(
        minX: CGFloat,
        maxX: CGFloat,
        topY: CGFloat,
        menuBarBottomY: CGFloat,
        by frontRects: [CGRect]
    ) -> Bool {
        guard !frontRects.isEmpty else { return false }

        let perchTopY = max(menuBarBottomY, topY - 70.0)
        let perchBand = CGRect(
            x: minX,
            y: perchTopY,
            width: max(0, maxX - minX),
            height: (topY + 12.0) - perchTopY
        )

        var openIntervals: [(CGFloat, CGFloat)] = [(minX, maxX)]
        for front in frontRects {
            guard front.intersects(perchBand) else { continue }
            let cutMinX = front.minX
            let cutMaxX = front.maxX
            var nextIntervals: [(CGFloat, CGFloat)] = []
            for (segMin, segMax) in openIntervals {
                if cutMaxX <= segMin || cutMinX >= segMax {
                    nextIntervals.append((segMin, segMax))
                } else {
                    if cutMinX > segMin {
                        nextIntervals.append((segMin, cutMinX))
                    }
                    if cutMaxX < segMax {
                        nextIntervals.append((cutMaxX, segMax))
                    }
                }
            }
            openIntervals = nextIntervals
            if openIntervals.isEmpty {
                return true
            }
        }

        let totalWidth = maxX - minX
        var uncoveredTotal: CGFloat = 0
        var maxContiguous: CGFloat = 0
        for (segMin, segMax) in openIntervals {
            let span = segMax - segMin
            uncoveredTotal += span
            if span > maxContiguous {
                maxContiguous = span
            }
        }

        let requiredContiguous = min(minimumUncoveredPerchWidth, totalWidth * 0.6)
        return maxContiguous < requiredContiguous || uncoveredTotal < totalWidth * 0.5
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let n = any as? Int { return n }
        if let n = any as? NSNumber { return n.intValue }
        return nil
    }

    private static func pidValue(_ any: Any?) -> pid_t {
        if let p = any as? pid_t { return p }
        if let n = any as? NSNumber { return pid_t(n.int32Value) }
        return -1
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let n = any as? NSNumber { return n.doubleValue }
        return nil
    }
}
