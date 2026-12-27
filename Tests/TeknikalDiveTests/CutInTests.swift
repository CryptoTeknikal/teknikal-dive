import AVFoundation
import XCTest

@testable import DiveCore
@testable import TeknikalDive

@MainActor
final class CutInTests: XCTestCase {
    private static let reply = """
        I opened Safari and found the page. There are three meetings today, the first one is at nine with \
        the design team, then lunch, and after that a call with the bank about the new account.
        """

    private final class Room {
        private let process = Process()
        private let door = Pipe()

        init(_ tool: String, echo: Int, _ words: URL) throws {
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = ["\(echo)", words.path]
            process.standardInput = door
            try process.run()
        }

        func talk() throws { try door.fileHandleForWriting.write(contentsOf: Data("\n".utf8)) }
        func close() { process.terminate() }
    }

    private func spoken(_ words: String, by voice: String) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        let say = try Process.run(
            URL(fileURLWithPath: "/usr/bin/say"),
            arguments: ["-v", voice, "--data-format=LEI16@\(Voice.sampleRate)", "-o", file.path, words])
        say.waitUntilExit()
        return file
    }

    private func samples(of file: URL) throws -> [Int16] {
        let audio = try AVAudioFile(forReading: file, commonFormat: .pcmFormatInt16, interleaved: true)
        let buffer = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)))
        try audio.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.int16ChannelData![0], count: Int(buffer.frameLength)))
    }

    private func untilEnded(_ speaker: Speaker) async throws {
        while speaker.isSounding { try await Task.sleep(for: .milliseconds(10)) }
    }

    func testTheReplyStopsWhenSomeoneTalksAndNotByItself() async throws {
        guard let tool = ProcessInfo.processInfo.environment["DIVE_ROOM"] else { throw XCTSkip("Set DIVE_ROOM") }
        let reply = try samples(of: spoken(CutInTests.reply, by: "Samantha"))
        let words = try spoken("Wait, stop. Move the bank call to tomorrow morning.", by: "Daniel")
        for (echo, limit) in [(-30, 0.5), (-18, 2)] {
            var isHeard = false
            for _ in 0..<3 where !isHeard {
                isHeard = try await converse(in: Room(tool, echo: echo, words), "echo \(echo) dB", reply, limit)
            }
            XCTAssertTrue(isHeard, "Nobody can cut in, echo \(echo) dB")
        }
    }

    private func converse(in room: Room, _ name: String, _ reply: [Int16], _ limit: Double) async throws -> Bool {
        defer { room.close() }
        try await Task.sleep(for: .seconds(1))
        let microphone = Microphone()
        let speaker = Speaker()
        var leaks = 0
        speaker.onLeak = { leaks += 1 }
        var count = 0
        var interruptions = 0
        let listening = Task {
            for await frame in microphone.frames {
                count += 1
                if speaker.isSounding, !speaker.interrupted(by: frame).isEmpty { interruptions += 1 }
            }
        }
        defer { listening.cancel() }
        func assertItHears(_ when: String) async throws {
            let before = count
            try await Task.sleep(for: .seconds(1))
            XCTAssertGreaterThan(count - before, 30, "The microphone is deaf \(when), \(name)")
        }

        try await microphone.start()
        try await assertItHears("at the start")
        let asked = Date()
        try await speaker.say({ reply }, through: Task { await microphone.cancelEcho() })
        print("\(name): the first reply waited", Date().timeIntervalSince(asked), "s")
        XCTAssertTrue(microphone.isCancellingEcho)

        try await Task.sleep(for: .seconds(5))
        let lasted = speaker.isSounding
        try room.talk()
        let talkedAt = Date()
        while !speaker.isQuiet { try await Task.sleep(for: .milliseconds(10)) }
        let took = Date().timeIntervalSince(talkedAt)
        try await untilEnded(speaker)
        let sure = Date().timeIntervalSince(talkedAt)
        let cuts = interruptions
        let isHeard = leaks == 0
        try await Task.sleep(for: .seconds(4))
        XCTAssertTrue(microphone.isCancellingEcho, "The next reply has to open the canceller again")
        let again = Date()
        let short = Array(reply.prefix(3 * Voice.sampleRate))
        try await speaker.say({ short }, through: Task { await microphone.cancelEcho() })
        try await untilEnded(speaker)
        let played = Date().timeIntervalSince(again)
        print("\(name): quiet \(took) s after the first word, ended after \(sure) s, cancelling \(isHeard), lasted \(lasted), second reply \(played) s")
        XCTAssertTrue(lasted, "It stopped by itself, \(name)")
        XCTAssertGreaterThan(played, 3, "The second reply cut itself short, \(name)")
        if isHeard {
            XCTAssertLessThan(took, limit)
            XCTAssertLessThan(sure, limit + 1)
            XCTAssertEqual(cuts, 1)
        }

        try await microphone.rest()
        XCTAssertFalse(microphone.isCancellingEcho)
        try await assertItHears("after the conversation")
        microphone.stop()
        return isHeard
    }
}
