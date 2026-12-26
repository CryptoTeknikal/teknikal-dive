import AVFoundation
import AppKit
import ApplicationServices

enum Permission: CaseIterable {
    case control, screen, microphone

    var name: String {
        switch self {
        case .control: return "Control your Mac"
        case .screen: return "See the screen"
        case .microphone: return "Hear you"
        }
    }

    var place: String {
        switch self {
        case .control:
            let version = ProcessInfo.processInfo.operatingSystemVersion
            guard version.majorVersion >= 27 else { return "Accessibility" }
            return version.minorVersion >= 3 ? "System & App Protection Override" : "Device Control and Data Access"
        case .screen: return "Screen Recording"
        case .microphone: return "Microphone"
        }
    }

    var isGiven: Bool {
        switch self {
        case .control: return AXIsProcessTrusted()
        case .screen: return CGPreflightScreenCaptureAccess()
        case .microphone: return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        }
    }

    func ask() {
        switch self {
        case .control:
            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        case .screen: CGRequestScreenCaptureAccess()
        case .microphone:
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else { break }
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
            return
        }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!)
    }

    private var anchor: String {
        switch self {
        case .control: return "Privacy_Accessibility"
        case .screen: return "Privacy_ScreenCapture"
        case .microphone: return "Privacy_Microphone"
        }
    }
}
