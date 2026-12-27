import AudioToolbox
import DiveCore
import os

final class Duplex: @unchecked Sendable {
    private static let rate = 48000
    private static let perHeard = rate / UtteranceDetector.sampleRate

    private let onFrame: @Sendable ([Int16]) -> Void
    private let state = OSAllocatedUnfairLock(initialState: State())
    private var unit: AudioUnit?
    private var rest: [Int16] = []

    private struct State {
        var isListening = false
        var samples: [Int16] = []
        var next = 0
        var played = 0
        var isPaused = false
        var onEnd: (@Sendable () -> Void)?

        mutating func silence() -> (@Sendable () -> Void)? {
            defer { (samples, next, onEnd, isPaused) = ([], 0, nil, false) }
            return onEnd
        }
    }

    init(onFrame: @escaping @Sendable ([Int16]) -> Void) throws {
        self.onFrame = onFrame
        try open()
    }

    deinit { close() }

    var isSettled: Bool { state.withLock { Double($0.played) > CutIn.settledAfter * Double(Duplex.rate) } }

    func listen() { state.withLock { $0.isListening = true } }

    func play(_ samples: [Int16], onEnd: @escaping @Sendable () -> Void) {
        let raised = Rate.raise(samples, by: Duplex.rate / Voice.sampleRate)
        state.withLock { ($0.samples, $0.next, $0.onEnd, $0.isPaused) = (raised, 0, onEnd, false) }
    }

    var isPaused: Bool { state.withLock { $0.isPaused } }

    func pause() { state.withLock { $0.isPaused = true } }

    func resume() {
        state.withLock {
            $0.isPaused = false
            $0.next = max(0, $0.next - Duplex.rate / 5)
        }
    }

    func silence() { _ = state.withLock { $0.silence() } }

    func close() {
        if let unit {
            AudioOutputUnitStop(unit)
            AudioUnitUninitialize(unit)
            AudioComponentInstanceDispose(unit)
        }
        unit = nil
        state.withLock { $0.silence() }?()
    }

    private func open() throws {
        var wanted = AudioComponentDescription(
            componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_VoiceProcessingIO,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &wanted) else { throw DiveError("No echo canceller") }
        try check(AudioComponentInstanceNew(component, &unit))
        try set(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, Duplex.format)
        try set(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, Duplex.format)
        try set(kAUVoiceIOProperty_VoiceProcessingEnableAGC, kAudioUnitScope_Global, 1, UInt32(0))
        try set(
            kAUVoiceIOProperty_OtherAudioDuckingConfiguration, kAudioUnitScope_Global, 0,
            AUVoiceIOOtherAudioDuckingConfiguration(mEnableAdvancedDucking: false, mDuckingLevel: .min))
        let me = Unmanaged.passUnretained(self).toOpaque()
        try set(
            kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
            AURenderCallbackStruct(
                inputProc: { me, _, _, _, count, buffers in
                    Unmanaged<Duplex>.fromOpaque(me).takeUnretainedValue().fill(buffers, Int(count))
                }, inputProcRefCon: me))
        try set(
            kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0,
            AURenderCallbackStruct(
                inputProc: { me, flags, time, _, count, _ in
                    Unmanaged<Duplex>.fromOpaque(me).takeUnretainedValue().take(flags, time, count)
                }, inputProcRefCon: me))
        guard let unit else { return }
        try check(AudioUnitInitialize(unit))
        try check(AudioOutputUnitStart(unit))
    }

    private func fill(_ buffers: UnsafeMutablePointer<AudioBufferList>?, _ count: Int) -> OSStatus {
        guard let output = buffers?.pointee.mBuffers.mData?.assumingMemoryBound(to: Int16.self) else { return noErr }
        let onEnd = state.withLockUnchecked { state -> (@Sendable () -> Void)? in
            let given = state.isPaused ? 0 : min(state.samples.count - state.next, count)
            for index in 0..<count { output[index] = index < given ? state.samples[state.next + index] : 0 }
            state.next += given
            state.played += given
            return state.next == state.samples.count ? state.silence() : nil
        }
        onEnd?()
        return noErr
    }

    private func take(
        _ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, _ time: UnsafePointer<AudioTimeStamp>, _ count: UInt32
    ) -> OSStatus {
        guard let unit else { return noErr }
        var samples = [Int16](repeating: 0, count: Int(count))
        let status = samples.withUnsafeMutableBytes { bytes in
            var list = AudioBufferList(
                mNumberBuffers: 1,
                mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
            return AudioUnitRender(unit, flags, time, 1, count, &list)
        }
        guard status == noErr else { return status }
        guard state.withLock({ $0.isListening }) else { return noErr }
        rest += samples
        let whole = UtteranceDetector.frame * Duplex.perHeard
        while rest.count >= whole {
            onFrame(Rate.lower(Array(rest.prefix(whole)), by: Duplex.perHeard))
            rest.removeFirst(whole)
        }
        return noErr
    }

    private func set<Value>(
        _ property: AudioUnitPropertyID, _ scope: AudioUnitScope, _ bus: AudioUnitElement, _ value: Value
    ) throws {
        guard let unit else { return }
        try withUnsafeBytes(of: value) {
            try check(AudioUnitSetProperty(unit, property, scope, bus, $0.baseAddress, UInt32($0.count)))
        }
    }

    private func check(_ status: OSStatus) throws {
        guard status == noErr else { throw DiveError("The echo canceller did not start (\(status))") }
    }

    private static let format = AudioStreamBasicDescription(
        mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2,
        mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
}
