import AppKit
import SwiftUI

final class BarPanel: NSPanel {
    var takesKeys = true
    override var canBecomeKey: Bool { takesKeys }
}

@MainActor
final class Stage {
    private let bar: BarPanel
    private let ring: NSPanel
    private let ringView = RingView()
    private var size = CGSize(width: 460, height: 80)

    init() {
        bar = BarPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        ring = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        for panel in [bar, ring] {
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
        }
        bar.becomesKeyOnlyIfNeeded = true
        bar.isMovableByWindowBackground = true
        ring.ignoresMouseEvents = true
        ring.contentView = ringView
    }

    func fill(_ view: some View) {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        bar.contentView = host
    }

    func fit(_ wanted: CGSize) {
        guard wanted.height > 0 else { return }
        size = wanted
        var frame = bar.frame
        let isWidthNew = abs(frame.width - size.width) > 0.5
        guard isWidthNew || abs(frame.height - size.height) > 0.5 else { return }
        frame.origin.x += (frame.width - size.width) / 2
        frame.size = size
        if isWidthNew, let screen = (bar.screen ?? NSScreen.main)?.visibleFrame {
            frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - size.width))
        }
        bar.setFrame(frame, display: true)
    }

    func showBar() {
        guard !bar.isVisible else { return }
        if let screen = NSScreen.main?.visibleFrame, !bar.setFrameUsingName("bar") {
            bar.setFrameOrigin(NSPoint(x: screen.midX - bar.frame.width / 2, y: screen.minY + 24))
        }
        fit(size)
        bar.orderFrontRegardless()
    }

    func hideBar() {
        bar.saveFrame(usingName: "bar")
        bar.orderOut(nil)
    }

    func giveKeysBack() async {
        guard bar.isKeyWindow else { return }
        bar.takesKeys = false
        bar.orderOut(nil)
        bar.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(60))
        bar.takesKeys = true
    }

    func stepAside(_ aside: Bool) async {
        bar.ignoresMouseEvents = aside
        if aside { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func show(_ frame: CGRect) async {
        let height = NSScreen.screens.first?.frame.height ?? 0
        let wide = frame.insetBy(dx: -5, dy: -5)
        ring.setFrame(NSRect(x: wide.minX, y: height - wide.maxY, width: wide.width, height: wide.height), display: true)
        ring.alphaValue = 1
        ring.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(110))
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0.6
        ring.animator().alphaValue = 0
        NSAnimationContext.endGrouping()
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
