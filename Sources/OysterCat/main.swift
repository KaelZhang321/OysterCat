import Foundation
import AppKit

private func runOysterCat() {
    let args = Array(CommandLine.arguments.dropFirst())

    if args.contains("--test") {
        let code = VerificationSuite.runAll()
        exit(code)
    }

    let myPid = ProcessInfo.processInfo.processIdentifier
    let myBundleId = Bundle.main.bundleIdentifier ?? "com.kael.oystercat"
    let existing = NSWorkspace.shared.runningApplications.filter {
        $0.processIdentifier != myPid &&
        ($0.bundleIdentifier == myBundleId || $0.localizedName == "OysterCat")
    }

    let exiting = args.contains("--exit")
    if exiting || !existing.isEmpty {
        let dnc = DistributedNotificationCenter.default()
        if exiting {
            dnc.post(name: Notification.Name("com.kael.oystercat.exit"), object: nil)
        } else {
            dnc.post(name: Notification.Name("com.kael.oystercat.open"), object: nil)
        }
        exit(0)
    }

    let app = NSApplication.shared
    let controller = AppController(openDashboardOnLaunch: args.contains("--dashboard"))
    app.delegate = controller
    withExtendedLifetime(controller) {
        app.run()
    }
}

runOysterCat()
