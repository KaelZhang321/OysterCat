import Foundation

enum ResourceLoader {
    static let resourceRoot: URL = {
        if let bundleRes = Bundle.main.resourceURL {
            if FileManager.default.fileExists(atPath: bundleRes.appendingPathComponent("assets/cat0.png").path) {
                return bundleRes
            }
        }
        let exeURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        var dir = exeURL.deletingLastPathComponent()
        for _ in 0..<6 {
            let resDir = dir.appendingPathComponent("Resources")
            if FileManager.default.fileExists(atPath: resDir.appendingPathComponent("assets/cat0.png").path) {
                return resDir
            }
            dir = dir.deletingLastPathComponent()
        }
        let cwdRes = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")
        if FileManager.default.fileExists(atPath: cwdRes.appendingPathComponent("assets/cat0.png").path) {
            return cwdRes
        }
        return Bundle.main.resourceURL ?? cwdRes
    }()

    static func assetURL(_ filename: String) -> URL {
        resourceRoot.appendingPathComponent("assets").appendingPathComponent(filename)
    }

    static func soundURL(_ filename: String) -> URL {
        resourceRoot.appendingPathComponent("sounds").appendingPathComponent(filename)
    }

    static func loadAssetData(_ filename: String) -> Data? {
        try? Data(contentsOf: assetURL(filename))
    }

    static func loadSoundData(_ filename: String) -> Data? {
        try? Data(contentsOf: soundURL(filename))
    }
}
