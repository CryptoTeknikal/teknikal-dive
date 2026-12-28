import CWindows
import DiveCore
import Foundation

@MainActor
final class BarStage: Stage {
    private var size = CGSize.zero
    private var place: BarPlace?
    private var isDragging = false
    private(set) var isShown = false
    let pointer = Pointer()
    private let save: ([Double]) -> Void

    init(place saved: [Double]?, save: @escaping ([Double]) -> Void) {
        place = saved.flatMap { BarPlace($0) }
        self.save = save
    }

    func fit(_ wanted: CGSize) {
        guard wanted.height > 0 else { return }
        size = wanted
        settle()
    }

    func show() {
        guard !isShown else { return }
        isShown = true
        settle()
    }

    func hide() {
        isShown = false
        ui_show_bar(false)
    }

    func dragged(right: Double, down: Double) {
        isDragging = true
        place = place?.moved(right: right, up: -down)
        settle()
    }

    func dropped() {
        isDragging = false
        guard let place else { return }
        self.place = BarPlace(place.frame(size, keptOn: BarStage.screens))
        settle()
        save(self.place?.saved ?? [])
    }

    func settle() {
        let screens = BarStage.screens
        if place == nil { place = screens.first.map { BarPlace(firstOn: $0) } }
        guard isShown, size.height > 0, let place else { return }
        let frame = isDragging ? place.frame(size) : place.frame(size, keptOn: screens)
        ui_place_bar(
            Area(left: Int32(frame.minX), top: Int32(-frame.maxY), right: Int32(frame.maxX), bottom: Int32(-frame.minY)))
        ui_show_bar(true)
    }

    private static var screens: [CGRect] {
        var found: [CGRect] = []
        withUnsafeMutablePointer(to: &found) { found in
            ui_work_areas(found) { context, area in
                let up = Area(left: area.left, top: -area.bottom, right: area.right, bottom: -area.top)
                context?.assumingMemoryBound(to: [CGRect].self).pointee.append(CGRect(up))
            }
        }
        return found
    }

    nonisolated func glide(to point: CGPoint, marking frame: CGRect?) async -> Bool {
        await pointer.glide(to: point, marking: frame)
    }

    nonisolated func hover(over frame: CGRect) async { pointer.hover(over: frame) }
    nonisolated func press() async { pointer_press() }
    nonisolated func unmark() async { pointer_unmark() }

    nonisolated func stepAside(_ aside: Bool) async {
        ui_step_aside(aside)
        if aside { try? await Task.sleep(for: .milliseconds(20)) }
    }

    nonisolated func leavePicture(_ left: Bool) async {
        pointer_leave_picture(left)
        ui_leave_picture(left)
    }

    nonisolated func giveKeysBack() async {
        ui_give_keys_back()
        try? await Task.sleep(for: .milliseconds(60))
    }
}
