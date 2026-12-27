import AppKit

let arguments = CommandLine.arguments.dropFirst().compactMap { Double($0) }
guard arguments.count == 4 else { fatalError("drag_bar.swift <from left, or right when negative> <from bottom> <move right> <move up>") }

guard let before = bar() else { fatalError("The bar is not on the screen") }
let start = CGPoint(x: (arguments[0] < 0 ? before.maxX : before.minX) + arguments[0], y: before.maxY - arguments[1])
post(.leftMouseDown, start)
for step in 1...20 {
    let part = Double(step) / 20
    post(.leftMouseDragged, CGPoint(x: start.x + arguments[2] * part, y: start.y - arguments[3] * part))
}
post(.leftMouseUp, CGPoint(x: start.x + arguments[2], y: start.y - arguments[3]))
usleep(400_000)
print(bar().map { "\(Int($0.midX - before.midX)) \(Int(before.maxY - $0.maxY))" } ?? "gone")

func post(_ kind: CGEventType, _ point: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)?
        .post(tap: .cghidEventTap)
    usleep(30_000)
}

func bar() -> CGRect? {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return windows.filter { ($0[kCGWindowOwnerPID as String] as? pid_t).map(isDive) ?? false }
        .filter { $0[kCGWindowLayer as String] as? Int == NSWindow.Level.statusBar.rawValue }
        .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
        .first { $0.width > 300 }
}

func isDive(_ pid: pid_t) -> Bool {
    NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "id.cryptoteknikal.dive"
}
