import CWindows
import DiveCore
import Foundation

enum Apps {
    private struct App {
        let name: String
        let id: String
    }

    static func open(_ name: String) async throws {
        let running = list { apps_running($0, $1) }
        if let index = AppNames.best(name, among: running.map(\.name)), try await show(running[index]) { return }
        let known = list { apps_list($0, $1) }
        guard let index = AppNames.best(name, among: known.map(\.name)) else {
            throw DiveError("There is no app called \(name)")
        }
        let before = ScreenReader.front()?.frame
        guard apps_start(known[index].id) else { throw DiveError("\(known[index].name) did not open") }
        for _ in 0..<60 {
            try await Task.sleep(for: .milliseconds(75))
            if let now = ScreenReader.front(), now.frame != before { break }
        }
    }

    private static func show(_ app: App) async throws -> Bool {
        for _ in 0..<8 {
            guard apps_show(app.id) else { return false }
            try await Task.sleep(for: .milliseconds(200))
            if apps_is_front(app.id) { return true }
        }
        return false
    }

    private static func list(_ ask: (UnsafeMutableRawPointer, OnApp) -> Void) -> [App] {
        var found: [App] = []
        withUnsafeMutablePointer(to: &found) { found in
            ask(found) { context, name, id in
                guard let context, let name, let id else { return }
                context.assumingMemoryBound(to: [App].self).pointee.append(
                    App(name: String(cString: name), id: String(cString: id)))
            }
        }
        return found
    }
}
