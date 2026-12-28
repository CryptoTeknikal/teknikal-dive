import CWindows
import DiveCore
import Foundation

public enum Launch {
    private static let (messages, sink) = AsyncStream.makeStream(of: String.self)

    @MainActor
    public static func main() async {
        let arguments = CommandLine.arguments
        if arguments.count == 3, arguments[1] == "bridge" { exit(Link.carry(to: arguments[2]) ? 0 : 1) }
        guard ui_is_only() else { exit(0) }
        quiet_console()
        let model = Model()
        let folder = Bundle.main.bundleURL
        let local = ProcessInfo.processInfo.environment["LOCALAPPDATA"] ?? NSTemporaryDirectory()
        let version = (try? String(contentsOf: folder.appendingPathComponent("VERSION"), encoding: .utf8)) ?? ""
        let title = "Teknikal Dive \(version.trimmingCharacters(in: .whitespacesAndNewlines))"
        guard ui_start(path(folder.appendingPathComponent("pages")), "\(local)\\Teknikal Dive\\WebView2", title, receive) else {
            ui_say("Teknikal Dive", "Teknikal Dive needs Microsoft Edge WebView2. Install it, then open Teknikal Dive again.")
            exit(1)
        }
        _ = watch_user(receive)
        let words = arguments.firstIndex(of: "--say").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        Task { await model.begin(saying: words) }
        for await json in messages {
            if let message = Message(json) { model.received(message) }
        }
    }

    private static let receive: OnMessage = { json in
        if let json { sink.yield(String(cString: json)) }
    }

    private static func path(_ url: URL) -> String {
        url.withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } ?? "" }
    }
}
