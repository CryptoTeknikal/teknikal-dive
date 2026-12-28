import DiveCore
import Foundation

enum ClaudeCode {
    enum Status { case checking, missing, signedOut, ready }

    static func find(_ chosen: String?) -> String? {
        if let chosen { return chosen }
        let environment = ProcessInfo.processInfo.environment
        let known = [
            ("USERPROFILE", ".local\\bin"), ("LOCALAPPDATA", "Microsoft\\WinGet\\Links"),
            ("APPDATA", "npm\\node_modules\\@anthropic-ai\\claude-code\\bin"),
        ].compactMap { name, rest in environment[name].map { "\($0)\\\(rest)" } }
        let path = environment.first { $0.key.lowercased() == "path" }?.value ?? ""
        return (known + path.split(separator: ";").map(String.init))
            .map { "\($0)\\claude.exe" }
            .first(where: FileManager.default.fileExists)
    }

    static func status(_ path: String?) async -> Status {
        guard let path else { return .missing }
        let output = await run(path, ["auth", "status"])
        let json = try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any]
        return json?["loggedIn"] as? Bool == true ? .ready : .signedOut
    }

    private static func run(_ path: String, _ arguments: [String]) async -> String {
        await withCheckedContinuation { done in
            Thread.detachNewThread {
                let process = Process()
                let output = Pipe()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                process.standardOutput = output
                process.standardError = FileHandle.nowhere
                process.standardInput = FileHandle.nowhere
                guard (try? process.run()) != nil else { return done.resume(returning: "") }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: String(decoding: data, as: UTF8.self))
            }
        }
    }
}
