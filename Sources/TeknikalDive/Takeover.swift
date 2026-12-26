import AppKit

@MainActor
final class Takeover {
    private static let escape: UInt16 = 53
    private static let enoughMovement: CGFloat = 70

    private let onStop: () -> Void
    private let onHold: () -> Void
    private var monitors: [Any?] = []
    private var lastEscape = Date.distantPast
    private var moved: CGFloat = 0
    private var movedSince = Date.distantPast

    init(onStop: @escaping () -> Void, onHold: @escaping () -> Void) {
        self.onStop = onStop
        self.onHold = onHold
        let kinds: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel, .keyDown,
        ]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] event in
            MainActor.assumeIsolated { self?.saw(event) }
        })
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { if event.keyCode == Takeover.escape { self?.escaped() } }
            return event
        })
    }

    private func saw(_ event: NSEvent) {
        guard !Hands.isOurs(event) else { return }
        if event.type == .keyDown, event.keyCode == Takeover.escape { return escaped() }
        guard event.type == .mouseMoved else { return onHold() }
        if Date().timeIntervalSince(movedSince) > 1 {
            movedSince = Date()
            moved = 0
        }
        moved += abs(event.deltaX) + abs(event.deltaY)
        if moved > Takeover.enoughMovement {
            moved = 0
            onHold()
        }
    }

    private func escaped() {
        if Date().timeIntervalSince(lastEscape) < 1 { onStop() }
        lastEscape = Date()
    }
}
