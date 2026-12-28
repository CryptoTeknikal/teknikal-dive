#if os(Windows)
    import CWindows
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
    }
#endif
