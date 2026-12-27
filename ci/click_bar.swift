import AppKit

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let bars = windows.filter { ($0[kCGWindowOwnerPID as String] as? pid_t).map(isDive) ?? false }
    .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
guard let bar = bars.max(by: { $0.width < $1.width }) else { fatalError("The bar is not on the screen: \(windows)") }
let field = CGPoint(x: bar.midX, y: bar.maxY - 29)
for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: field, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(80_000)
}
print("Clicked \(field) in \(bar)")

func isDive(_ pid: pid_t) -> Bool {
    NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "id.cryptoteknikal.dive"
}
