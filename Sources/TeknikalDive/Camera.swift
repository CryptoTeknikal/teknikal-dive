import AppKit
import DiveCore
import ScreenCaptureKit

struct Camera {
    struct Shot {
        let picture: DiveCore.Picture
        let area: CGRect

        func point(x: Double, y: Double) -> CGPoint {
            CGPoint(
                x: area.minX + x / Double(picture.width) * area.width,
                y: area.minY + y / Double(picture.height) * area.height)
        }
    }

    private static let widest = 1366.0

    static func take(around point: CGPoint) async -> Shot? {
        guard CGPreflightScreenCaptureAccess(),
            let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
            let display = content.displays.first(where: { $0.frame.contains(point) }) ?? content.displays.first
        else { return nil }
        let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
        let scale = min(1, widest / display.frame.width)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(display.frame.width * scale)
        configuration.height = Int(display.frame.height * scale)
        configuration.showsCursor = true
        guard
            let image = try? await SCScreenshotManager.captureImage(
                contentFilter: filter, configuration: configuration),
            let jpeg = NSBitmapImageRep(cgImage: image).representation(
                using: .jpeg, properties: [.compressionFactor: 0.6])
        else { return nil }
        return Shot(picture: DiveCore.Picture(jpeg: jpeg, width: image.width, height: image.height), area: display.frame)
    }
}
