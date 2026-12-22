import CoreGraphics
import Foundation

// Strict FRONTMOST-WINDOW-ONLY Physical Edge Probe for OysterCat v3.1
// Privacy-first: reads ONLY window geometry rectangles (never reads titles, contents, or keystrokes).
// Rule: ONLY the #1 outermost foreground user application window is eligible for physical cat climbing.
// Background windows behind it are NEVER returned.

let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
    print("[]")
    exit(0)
}

let mainBounds = CGDisplayBounds(CGMainDisplayID())
var results: [[String: Any]] = []

for dict in infoList {
    guard let layer = dict[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
    let alpha = (dict[kCGWindowAlpha as String] as? Double) ?? 1.0
    if alpha < 0.90 { continue }

    if let owner = dict[kCGWindowOwnerName as String] as? String {
        let lower = owner.lowercased()
        if lower.contains("godot") || lower.contains("oystercat") || lower == "dock"
            || lower == "window server" || lower == "wallpaper"
            || lower == "control center" || lower == "notification center"
            || lower == "spotlight" || lower == "systemuiserver" {
            continue
        }
    }
    guard let boundsDict = dict[kCGWindowBounds as String] as? [String: Any],
          let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
        continue
    }
    guard rect.width >= 260, rect.height >= 180 else { continue }

    // THIS is the #1 outermost foreground user window.
    // Evaluate ONLY this window and immediately stop — NEVER inspect windows behind it!
    let leftExposed = (rect.minX >= mainBounds.minX + 48) && (rect.minX <= mainBounds.maxX - 180)
    let rightExposed = (rect.maxX <= mainBounds.maxX - 48) && (rect.maxX >= mainBounds.minX + 180)
    let notMaximized = rect.width < (mainBounds.width - 40)

    if notMaximized && (leftExposed || rightExposed) {
        results.append([
            "min_x": Double(rect.minX),
            "max_x": Double(rect.maxX),
            "top_y": Double(rect.minY),
            "bottom_y": Double(rect.maxY),
            "can_climb_left": leftExposed,
            "can_climb_right": rightExposed
        ])
    }
    break
}

if let data = try? JSONSerialization.data(withJSONObject: results),
   let str = String(data: data, encoding: .utf8) {
    print(str)
} else {
    print("[]")
}
