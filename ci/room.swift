import AVFoundation
import CoreAudio

func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
}

func device(_ name: String) -> AudioDeviceID {
    var translate = address(kAudioHardwarePropertyTranslateUIDToDevice)
    let uid = name as CFString
    var id = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    withUnsafePointer(to: uid) {
        _ = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &translate, UInt32(MemoryLayout<CFString>.size), $0, &size, &id)
    }
    guard id != 0 else { fatalError("No device \(name)") }
    return id
}

func makeDefault(_ selector: AudioObjectPropertySelector, _ name: String) {
    var place = address(selector)
    var id = device(name)
    AudioObjectSetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &place, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
}

func channel(_ list: UnsafePointer<AudioBufferList>) -> (UnsafeMutablePointer<Float>, frames: Int, step: Int) {
    let buffer = list.pointee.mBuffers
    let step = Int(buffer.mNumberChannels)
    let samples = buffer.mData!.assumingMemoryBound(to: Float.self)
    return (samples, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / step, step)
}

let rate = 48000.0
let echo = pow(10, Float(CommandLine.arguments[1])! / 20)
let file = try AVAudioFile(forReading: URL(fileURLWithPath: CommandLine.arguments[2]))
let recording = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
try file.read(into: recording)
let stretch = rate / file.processingFormat.sampleRate
let talk = (0..<Int(Double(recording.frameLength - 1) * stretch)).map {
    recording.floatChannelData![0][Int(Double($0) / stretch)] * 0.4
}

makeDefault(kAudioHardwarePropertyDefaultOutputDevice, "DiveSpeaker_UID")
makeDefault(kAudioHardwarePropertyDefaultInputDevice, "DiveMic_UID")
let speaker = device("DiveSpeaker_2_UID")
let microphone = device("DiveMic_2_UID")

let queue = DispatchQueue(label: "room", qos: .userInteractive)
var air = [Float](repeating: 0, count: 1 << 16)
var written = 0
var read = 0
var lag = 0
var said = talk.count
var fromSpeaker: AudioDeviceIOProcID?
var toMicrophone: AudioDeviceIOProcID?

AudioDeviceCreateIOProcIDWithBlock(&fromSpeaker, speaker, queue) { _, input, _, _, _ in
    let (samples, frames, step) = channel(input)
    for frame in 0..<frames {
        air[written % air.count] = samples[frame * step]
        written += 1
    }
}
AudioDeviceCreateIOProcIDWithBlock(&toMicrophone, microphone, queue) { _, _, _, output, _ in
    let (samples, frames, step) = channel(output)
    let isSteady = abs(written - read - lag) <= 768
    var place = isSteady ? read : written - 1024
    lag = written - place
    func past(_ index: Int) -> Float { index < 0 || index >= written ? 0 : air[index % air.count] }
    for frame in 0..<frames {
        var heard = (past(place) + 0.3 * past(place - 1104) + 0.15 * past(place - 2928)) * echo
        heard += Float.random(in: -0.0008...0.0008)
        if said < talk.count { heard += talk[said] }
        for each in 0..<step { samples[frame * step + each] = heard }
        place += 1
        said += 1
    }
    read = place
}
AudioDeviceStart(speaker, fromSpeaker)
AudioDeviceStart(microphone, toMicrophone)
while readLine() != nil { queue.sync { said = 0 } }
