import AppKit

final class BarPanel: NSPanel {
    private static let slack: CGFloat = 4

    var takesKeys = true
    var onDrag: ((CGVector) -> Void)?
    var onDrop: (() -> Void)?

    private var press: NSEvent?
    private var grip: NSPoint?
    private var isDragging = false

    override var canBecomeKey: Bool { takesKeys }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown where !isInTextBeingEdited(event.locationInWindow):
            press = event
            grip = convertPoint(toScreen: event.locationInWindow)
        case .leftMouseDragged where grip != nil:
            drag()
        case .leftMouseUp where isDragging:
            drop()
        case .leftMouseUp where press != nil:
            passClick(endingWith: event)
        default:
            super.sendEvent(event)
        }
    }

    override func orderOut(_ sender: Any?) {
        drop()
        super.orderOut(sender)
    }

    private func drag() {
        guard let from = grip else { return }
        let mouse = NSEvent.mouseLocation
        let moved = CGVector(dx: mouse.x - from.x, dy: mouse.y - from.y)
        guard isDragging || hypot(moved.dx, moved.dy) >= BarPanel.slack else { return }
        isDragging = true
        press = nil
        grip = mouse
        onDrag?(moved)
    }

    private func drop() {
        let wasDragging = isDragging
        press = nil
        grip = nil
        isDragging = false
        if wasDragging { onDrop?() }
    }

    private func passClick(endingWith release: NSEvent) {
        guard let press else { return }
        drop()
        NSApp.postEvent(release, atStart: true)
        super.sendEvent(press)
    }

    private func isInTextBeingEdited(_ point: NSPoint) -> Bool {
        guard isKeyWindow, let editor = firstResponder as? NSTextView, !editor.string.isEmpty else { return false }
        return editor.visibleRect.contains(editor.convert(point, from: nil))
    }
}
