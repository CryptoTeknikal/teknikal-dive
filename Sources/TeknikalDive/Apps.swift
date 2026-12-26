import AppKit
import DiveCore

enum Apps {
    private static let folders = [
        "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
        "/System/Library/CoreServices", NSHomeDirectory() + "/Applications",
    ]

    static func find(_ name: String) async -> URL? {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var known = running.compactMap { app in app.bundleURL.map { (app.localizedName ?? "", $0) } }
        for folder in folders {
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
            for entry in entries where entry.hasSuffix(".app") {
                let path = folder + "/" + entry
                let url = URL(fileURLWithPath: path)
                known.append((String(entry.dropLast(4)), url))
                known.append((FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""), url))
            }
        }
        return AppNames.best(name, among: known.map(\.0)).map { known[$0].1 }
    }
}
