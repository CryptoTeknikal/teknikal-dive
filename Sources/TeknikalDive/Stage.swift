import AppKit
import SwiftUI

final class BarPanel: NSPanel {
    var takesKeys = true
    override var canBecomeKey: Bool { takesKeys }
}

@MainActor
final class Stage {
    let pointer = Pointer()
    private let bar: BarPanel
    private var size = CGSize(width: 460, height: 80)

    init() {
        bar = BarPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        bar.level = .statusBar
        bar.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        bar.isOpaque = false
        bar.backgroundColor = .clear
        bar.hidesOnDeactivate = false
        bar.isReleasedWhenClosed = false
        bar.becomesKeyOnlyIfNeeded = true
        bar.isMovableByWindowBackground = true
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
}
