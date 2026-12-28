import AVFoundation
import CoreAudio
import DiveCore
import os

@MainActor
final class Microphone {
    let frames: AsyncStream<[Int16]>
    private let onFrame: @Sendable ([Int16]) -> Void
    private let openPlain: (@escaping @Sendable ([Int16]) -> Void) throws -> AnyObject
    private let patience: Duration
    private let lastSound = OSAllocatedUnfairLock(initialState: ContinuousClock.now)
    private var isWanted = false
    private var plain: AnyObject?
    private var duplex: Duplex?
    private var opening: Task<Duplex?, Never>?
    private var closing: Task<Void, Never>?
    private var watch: Task<Void, Never>?

    init(
        patience: Duration = .seconds(2),
        openPlain: @escaping (@escaping @Sendable ([Int16]) -> Void) throws -> AnyObject = { try PlainMicrophone(onFrame: $0) }
    ) {
        self.patience = patience
        self.openPlain = openPlain
        let (frames, sink) = AsyncStream.makeStream(of: [Int16].self)
        self.frames = frames
        onFrame = { [lastSound] in
            lastSound.withLock { $0 = .now }
            sink.yield($0)
        }
        for selector in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice] {
            var choice = AudioObjectPropertyAddress(
                mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &choice, .main) { [weak self] _, _ in
                Task { @MainActor [weak self] in try? await self?.rest() }
            }
        }
    }

    var isCancellingEcho: Bool { duplex != nil }

    func start() async throws {
        guard !isWanted else { return }
        isWanted = true
        do { try await usePlain() } catch {
            isWanted = false
            throw error
        }
        guard isWanted else { return }
        watch?.cancel()
        watch = Task { [weak self, patience] in
            while (try? await Task.sleep(for: patience / 4)) != nil { await self?.reopenIfSilent() }
        }
    }

    func stop() {
        isWanted = false
        watch?.cancel()
        plain = nil
        hangUp()
    }

    @discardableResult
    func cancelEcho() async -> Duplex? {
        guard isWanted else { return nil }
        if let duplex { return duplex }
        let mine = opening ?? Task.detached(priority: .userInitiated) { [onFrame] in try? Duplex(onFrame: onFrame) }
        opening = mine
        let opened = await mine.value
        guard opening == mine else { return duplex }
        opening = nil
        guard isWanted, let opened else {
            opened?.close()
            return nil
        }
        startWaiting()
        opened.listen()
        plain = nil
        duplex = opened
        return opened
    }

    func rest() async throws {
        guard duplex != nil else { return }
        hangUp()
        try await usePlain()
    }

    private func usePlain() async throws {
        await closing?.value
        guard isWanted, plain == nil, duplex == nil else { return }
        startWaiting()
        plain = try openPlain(onFrame)
    }

    private func startWaiting() { lastSound.withLock { $0 = .now } }

    private func reopenIfSilent() async {
        guard isWanted, opening == nil, lastSound.withLock({ $0.duration(to: .now) }) > patience else { return }
        plain = nil
        hangUp()
        try? await usePlain()
    }

    private func hangUp() {
        guard let ended = duplex else { return }
        duplex = nil
        closing = Task.detached(priority: .userInitiated) { ended.close() }
    }
}

final class PlainMicrophone: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: Double(UtteranceDetector.sampleRate), channels: 1, interleaved: true)!
    private let onFrame: @Sendable ([Int16]) -> Void
    private var rest: [Int16] = []
    private var watcher: NSObjectProtocol?

    init(onFrame: @escaping @Sendable ([Int16]) -> Void) throws {
        self.onFrame = onFrame
        try setUp()
        watcher = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.tearDown()
            try? self?.setUp()
        }
    }

    deinit {
        if let watcher { NotificationCenter.default.removeObserver(watcher) }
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
            onFrame(Array(rest.prefix(UtteranceDetector.frame)))
            rest.removeFirst(UtteranceDetector.frame)
        }
    }
}
