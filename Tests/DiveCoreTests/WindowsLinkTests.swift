#if os(Windows)
    import CWindows
    import FoundationNetworking
    import XCTest

    @testable import DiveCore

    final class WindowsLinkTests: XCTestCase {
        func testALongLineGoesThereAndBackWhole() async throws {
            let server = try SocketServer { Data($0.reversed()) }
            let link = link_connect(server.path)
            XCTAssertGreaterThanOrEqual(link, 0)
            let line = Data("a".utf8) + Data(repeating: 98, count: 300_000)
            XCTAssertTrue(Link.write(line + Data([10]), to: link))
            var lines = LineBuffer()
            var answers: [Data] = []
            var chunk = [UInt8](repeating: 0, count: 65536)
            while answers.isEmpty, case let count = link_read(link, &chunk, 65536), count > 0 {
                answers = lines.add(Data(chunk[0..<Int(count)]))
            }
            XCTAssertEqual(answers, [Data(line.reversed())])
            server.shut()
            XCTAssertLessThanOrEqual(link_read(link, &chunk, 65536), 0)
            link_close(link)
            XCTAssertFalse(FileManager.default.fileExists(atPath: server.path))
        }

        func testAMinuteOfSpeechIsSentWhole() async throws {
            let script = """
                from http.server import BaseHTTPRequestHandler, HTTPServer
                class Counter(BaseHTTPRequestHandler):
                    def do_POST(self):
                        text = f"{len(self.rfile.read(int(self.headers['Content-Length'])))} {self.headers['xi-api-key']}".encode()
                        self.send_response(201)
                        self.end_headers()
                        self.wfile.write(text)
                server = HTTPServer(("127.0.0.1", 0), Counter)
                print(server.server_port, flush=True)
                server.handle_request()
                """
            let server = Process()
            let output = Pipe()
            server.executableURL = URL(fileURLWithPath: "C:\\Windows\\System32\\cmd.exe")
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("counter-\(UUID().uuidString).py")
            try Data(script.utf8).write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            server.arguments = ["/d", "/c", "python", file.path]
            server.standardOutput = output
            try server.run()
            let port = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/speech?of=1")!, timeoutInterval: 10)
            request.httpMethod = "POST"
            request.setValue("kunci", forHTTPHeaderField: "xi-api-key")
            request.httpBody = Data(repeating: 7, count: 1_920_000)
            let (data, status) = try await request.fetch()
            XCTAssertEqual(status, 201)
            XCTAssertEqual(String(decoding: data, as: UTF8.self), "1920000 kunci")
        }

        func testAProgramCanWriteItsErrorsNowhere() throws {
            let program = Process()
            program.executableURL = URL(fileURLWithPath: "C:\\Windows\\System32\\cmd.exe")
            program.arguments = ["/d", "/c", "whoami 1>&2"]
            program.standardInput = FileHandle.nowhere
            program.standardError = FileHandle.nowhere
            try program.run()
            program.waitUntilExit()
            XCTAssertEqual(program.terminationStatus, 0)
        }
    }
#endif
