import CoreGraphics
import Foundation

enum Presence {
    static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    static var isDark: Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }
}

@MainActor
final class StayAwake {
    private let reason: String
    private var activity: NSObjectProtocol?

    init(_ reason: String) { self.reason = reason }

    func set(_ isWanted: Bool) {
        guard isWanted == (activity == nil) else { return }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = isWanted
            ? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: reason) : nil
    }
}
