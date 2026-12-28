import Foundation

public enum ClaudeEvent: Equatable, Sendable {
    case finished(String)
    case failed(String)

    public init?(line: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
            json["type"] as? String == "result"
        else { return nil }
        let text = json["result"] as? String ?? ""
        if json["is_error"] as? Bool == true {
            self = .failed(text.isEmpty ? "Claude stopped with an error" : text)
        } else {
            self = .finished(text)
        }
    }
}

public actor ClaudeSession: Brain {
    public struct Options: Equatable, Sendable {
        public var claude: String
        public var model: String
        public var effort: String
        public var bridge: [String]
        public var about: String

        public init(
            claude: String, model: String, effort: String = "low",
            bridge: [String] = ["/usr/bin/nc", "-U"], about: String = ""
        ) {
            self.claude = claude
            self.model = model
            self.effort = effort
            self.bridge = bridge
            self.about = about
        }
    }

    private let options: Options
    private let folder: URL
    private let act: @Sendable ([String: Any]) async -> ToolResult
    private let recall: (@Sendable (String) async -> String)?
    private let onEvent: @Sendable (ClaudeEvent) async -> Void
    private var process: Process?
    private var input: FileHandle?
    private var socket: SocketServer?
    private var asked = 0
    private var answered = 0
    private var stoppedAt = 0

    public init(
        options: Options, folder: URL, act: @escaping @Sendable ([String: Any]) async -> ToolResult,
        recall: (@Sendable (String) async -> String)? = nil,
        onEvent: @escaping @Sendable (ClaudeEvent) async -> Void
    ) {
        self.options = options
        self.folder = folder
        self.act = act
        self.recall = recall
        self.onEvent = onEvent
    }

    public func warmUp() async {
        do { try start() } catch { await onEvent(.failed(error.localizedDescription)) }
    }

    public func send(_ text: String) async {
        do {
            try start()
            try write(["type": "user", "message": ["role": "user", "content": text]])
            asked += 1
        } catch {
            end()
            await onEvent(.failed(error.localizedDescription))
        }
    }

    public func interrupt() async {
        guard process?.isRunning == true, answered < asked else { return }
        stoppedAt = asked
        try? write([
            "type": "control_request", "request_id": "stop-\(asked)", "request": ["subtype": "interrupt"],
        ])
    }

    public func end() {
        process?.terminationHandler = nil
        process?.terminate()
        socket?.shut()
        process = nil
        input = nil
        socket = nil
        asked = 0
        answered = 0
        stoppedAt = 0
    }

    static func arguments(_ options: Options, socket: String, recalls: Bool = false) -> [String] {
        let bridge = options.bridge + [socket]
        let servers: [String: Any] = [
            "mcpServers": [Platform.current.server: ["command": bridge[0], "args": Array(bridge.dropFirst())]]
        ]
        let config = (try? JSONSerialization.data(withJSONObject: servers)) ?? Data()
        return [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
            "--model", options.model, "--effort", options.effort, "--tools", "", "--strict-mcp-config",
            "--mcp-config", String(decoding: config, as: UTF8.self),
            "--allowedTools", Tool.names(recalls: recalls), "--setting-sources", "",
            "--system-prompt", Tool.prompt() + options.about, "--no-session-persistence",
        ]
    }

    private func start() throws {
        if process?.isRunning == true { return }
        end()
        let (act, recall) = (act, recall)
        let server = try SocketServer { line in await Tool.reply(to: line, act: act, recall: recall) }
        let claude = Process()
        let output = Pipe()
        let stdin = Pipe()
        claude.executableURL = URL(fileURLWithPath: options.claude)
        claude.arguments = ClaudeSession.arguments(options, socket: server.path, recalls: recall != nil)
        claude.currentDirectoryURL = folder
        claude.environment = ProcessInfo.processInfo.environment.merging(["MCP_TOOL_TIMEOUT": "600000"]) { $1 }
        claude.standardInput = stdin
        claude.standardOutput = output
        claude.standardError = FileHandle.nullDevice
        claude.terminationHandler = { [weak self] ended in
            Task { await self?.died(ended) }
        }
        do { try claude.run() } catch {
            server.shut()
            throw DiveError("Could not start Claude Code at \(options.claude)")
        }
        process = claude
        input = stdin.fileHandleForWriting
        socket = server
        Thread.detachNewThread { [weak self] in
            var lines = LineBuffer()
            while case let data = output.fileHandleForReading.availableData, !data.isEmpty {
                for line in lines.add(data) {
                    guard let event = ClaudeEvent(line: line) else { continue }
                    let handled = DispatchSemaphore(value: 0)
                    Task {
                        await self?.received(event)
                        handled.signal()
                    }
                    handled.wait()
                }
            }
        }
    }

    private func received(_ event: ClaudeEvent) async {
        answered += 1
        if answered > stoppedAt { await onEvent(event) }
    }

    private func died(_ ended: Process) async {
        guard ended === process else { return }
        end()
        await onEvent(.failed("Claude Code closed. Is it signed in? Run claude in Terminal once."))
    }

    private func write(_ message: [String: Any]) throws {
        guard let input else { throw DiveError("Claude Code is not running") }
        try input.write(contentsOf: JSONSerialization.data(withJSONObject: message) + Data([10]))
    }
}
