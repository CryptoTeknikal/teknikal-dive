import AppKit
import DiveCore
import SwiftUI

@MainActor
final class Stage {
    let pointer = Pointer()
    private let bar: BarPanel
    private var size = CGSize(width: 460, height: 80)
    private var place: BarPlace?
    private var isDragging = false
    private let store = UserDefaults.standard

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
        bar.allowsToolTipsWhenApplicationIsInactive = true
        bar.onDrag = { [weak self] in self?.drag($0) }
        bar.onDrop = { [weak self] in self?.drop() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.settle() } }
    }

    func fill(_ view: some View) {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        bar.contentView = host
    }

    func fit(_ wanted: CGSize) {
        guard wanted.height > 0 else { return }
        size = wanted
        settle()
    }

    func showBar() {
        guard !bar.isVisible else { return }
        if place == nil {
            let saved = store.array(forKey: "barPlace") as? [Double]
            place = saved.flatMap { BarPlace($0) } ?? NSScreen.main.map { BarPlace(firstOn: $0.visibleFrame) }
        }
        settle()
        bar.orderFrontRegardless()
    }

    func hideBar() { bar.orderOut(nil) }

    private func settle() {
        guard let place else { return }
        let frame =
            isDragging ? place.frame(size) : place.frame(size, keptOn: NSScreen.screens.map(\.visibleFrame))
        if frame != bar.frame { bar.setFrame(frame, display: true) }
    }

    private func drag(_ moved: CGVector) {
        if !isDragging { place = BarPlace(bar.frame) }
        isDragging = true
        place = place?.moved(right: moved.dx, up: moved.dy)
        settle()
    }

    private func drop() {
        isDragging = false
        settle()
        place = BarPlace(bar.frame)
        store.set(place?.saved, forKey: "barPlace")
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
