import AppKit
import DiveCore

@MainActor
final class Pointer {
    private static let half = CGSize(width: 480, height: 100)
    private static let besideTheMouse = CGVector(dx: 36, dy: -36)

    private let look = PointerLook()
    private let panel: NSPanel
    private let ring: NSPanel
    private var tip: CGPoint?
    private var leaving: Task<Void, Never>?
    private(set) var isWorking = false

    init() {
        panel = Pointer.overlay(PointerView.host(look, size: CGSize(width: Pointer.half.width * 2, height: Pointer.half.height * 2)))
        ring = Pointer.overlay(RingView())
    }

    func follow(_ event: DiveEvent, textSize: Double) {
        look.textSize = textSize
        switch event {
        case .doing(let text):
            work()
            look.label = text
            appear()
        case .working, .thinking:
            work()
            look.label = "Thinking"
        case .holding: look.label = "Paused, you have the Mac"
        case .asking: look.label = "Waiting for your OK"
        case .ready: leave()
        case .said, .reported, .failed: break
        }
    }

    func glide(to point: CGPoint, marking frame: CGRect? = nil) async {
        guard isWorking else { return }
        if let frame { mark(frame) }
        try? await Task.sleep(for: .seconds(aim(at: point)))
    }

    func hover(over frame: CGRect) {
        guard isWorking, !frame.isEmpty else { return }
        if let tip, Pointer.flipped(frame).contains(tip) { return }
        _ = aim(at: CGPoint(x: frame.midX, y: frame.midY))
    }

    func press() { look.presses += 1 }

    func unmark() { fade(ring, to: 0, seconds: 0.5) }

    private func aim(at point: CGPoint) -> Double {
        appear()
        let next = Pointer.flipped(CGRect(origin: point, size: .zero)).origin
        let seconds = Glide.seconds(from: tip ?? next, to: next)
        tip = next
        turnLabel()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(Pointer.frame(around: next), display: true)
        }
        return seconds
    }

    private func appear() {
        guard tip == nil else { return }
        let mouse = NSEvent.mouseLocation
        let start = CGPoint(x: mouse.x + Pointer.besideTheMouse.dx, y: mouse.y + Pointer.besideTheMouse.dy)
        tip = start
        turnLabel()
        panel.setFrame(Pointer.frame(around: start), display: true)
        panel.orderFrontRegardless()
        fade(panel, to: 1, seconds: 0.12)
    }

    private func turnLabel() {
        guard let tip, let screen = NSScreen.screens.first(where: { $0.frame.contains(tip) }) ?? NSScreen.main else { return }
        look.side = LabelSide(tip: tip, room: PointerView.room(textSize: look.textSize), screen: screen.frame)
    }

    private func mark(_ frame: CGRect) {
        ring.setFrame(Pointer.flipped(frame.insetBy(dx: -5, dy: -5)), display: true)
        ring.orderFrontRegardless()
        fade(ring, to: 1, seconds: 0.08)
    }

    private func work() {
        isWorking = true
        guard let leaving else { return }
        leaving.cancel()
        self.leaving = nil
        if tip != nil { fade(panel, to: 1, seconds: 0.12) }
    }

    private func leave() {
        isWorking = false
        unmark()
        leaving?.cancel()
        leaving = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            fade(panel, to: 0, seconds: 0.3)
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
            ring.orderOut(nil)
            tip = nil
        }
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, seconds: Double) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            panel.animator().alphaValue = alpha
        }
    }

    private static func frame(around tip: CGPoint) -> NSRect {
        NSRect(
            x: (tip.x - half.width).rounded(), y: (tip.y - half.height).rounded(), width: half.width * 2,
            height: half.height * 2)
    }

    private static func flipped(_ frame: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height)
    }

    private static func overlay(_ view: NSView) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: view.frame.size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.contentView = view
        return panel
    }
}

private final class RingView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 7, yRadius: 7)
        path.lineWidth = 3
        NSColor(Brand.blue).setStroke()
        path.stroke()
    }
}
