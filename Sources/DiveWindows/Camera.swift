import CWindows
import DiveCore
import Foundation

struct Camera {
    struct Shot {
        let picture: Picture
        let area: CGRect

        func point(x: Double, y: Double) -> CGPoint {
            CGPoint(
                x: area.minX + x / Double(picture.width) * area.width,
                y: area.minY + y / Double(picture.height) * area.height)
        }
    }

    private static let widest: Int32 = 1366

    static func take(around point: CGPoint) -> Shot? {
        var shot: Shot?
        withUnsafeMutablePointer(to: &shot) { shot in
            _ = screen_picture(Int32(point.x), Int32(point.y), widest, shot) { context, jpeg, size, width, height, area in
                guard let context, let jpeg else { return }
                let picture = Picture(jpeg: Data(bytes: jpeg, count: Int(size)), width: Int(width), height: Int(height))
                context.assumingMemoryBound(to: Shot?.self).pointee = Shot(picture: picture, area: CGRect(area))
            }
        }
        return shot
    }
}
