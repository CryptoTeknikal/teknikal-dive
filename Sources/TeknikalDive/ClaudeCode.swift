import Foundation

enum ClaudeCode {
    enum Status: Equatable { case checking, missing, signedOut, ready }

    private static let places = [
        NSHomeDirectory() + "/.local/bin/claude", NSHomeDirectory() + "/.claude/local/claude",
        "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
    ]

    static func find(_ chosen: String?) async -> String? {
        if let chosen { return chosen }
        if let known = places.first(where: FileManager.default.isExecutableFile) { return known }
        let output = await run("/bin/zsh", ["-lic", "command -v claude"])
        let path = output.split(separator: "\n").last.map(String.init) ?? ""
        return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }

    static func status(_ path: String?) async -> Status {
        guard let path else { return .missing }
        let output = await run(path, ["auth", "status"])
        let json = try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any]
        return json?["loggedIn"] as? Bool == true ? .ready : .signedOut
    }

    private static func run(_ path: String, _ arguments: [String]) async -> String {
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                let process = Process()
                let output = Pipe()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return done.resume(returning: "") }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: String(decoding: data, as: UTF8.self))
            }
        }
    }
}
