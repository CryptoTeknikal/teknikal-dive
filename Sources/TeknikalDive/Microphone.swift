import AVFoundation
import DiveCore

final class Microphone: @unchecked Sendable {
    let frames: AsyncStream<[Int16]>
    private let sink: AsyncStream<[Int16]>.Continuation
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: Double(UtteranceDetector.sampleRate), channels: 1, interleaved: true)!
    private var rest: [Int16] = []
    private var isWanted = false
    private var watcher: NSObjectProtocol?

    init() {
        (frames, sink) = AsyncStream.makeStream(of: [Int16].self)
        watcher = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self, self.isWanted else { return }
            self.tearDown()
            try? self.setUp()
        }
    }

    func start() throws {
        guard !isWanted else { return }
        try setUp()
        isWanted = true
    }

    func stop() {
        isWanted = false
        tearDown()
    }

    private func setUp() throws {
        let input = engine.inputNode
        let native = input.outputFormat(forBus: 0)
        guard native.sampleRate > 0, let converter = AVAudioConverter(from: native, to: format) else {
            throw DiveError("No microphone found")
        }
        rest = []
        input.installTap(onBus: 0, bufferSize: 1024, format: native) { [weak self] buffer, _ in
            self?.take(buffer, converter)
        }
        engine.prepare()
        do { try engine.start() } catch {
            tearDown()
            throw DiveError("The microphone did not start: \(error.localizedDescription)")
        }
    }

    private func tearDown() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func take(_ buffer: AVAudioPCMBuffer, _ converter: AVAudioConverter) {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
        var isGiven = false
        converter.convert(to: output, error: nil) { _, status in
            status.pointee = isGiven ? .noDataNow : .haveData
            defer { isGiven = true }
            return isGiven ? nil : buffer
        }
        guard let samples = output.int16ChannelData?[0] else { return }
        rest += UnsafeBufferPointer(start: samples, count: Int(output.frameLength))
        while rest.count >= UtteranceDetector.frame {
            sink.yield(Array(rest.prefix(UtteranceDetector.frame)))
            rest.removeFirst(UtteranceDetector.frame)
        }
    }
}
