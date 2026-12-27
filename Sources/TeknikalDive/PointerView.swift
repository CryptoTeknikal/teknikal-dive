import DiveCore
import SwiftUI

@MainActor
final class PointerLook: ObservableObject {
    @Published var label = ""
    @Published var side = LabelSide(isLeft: false, isAbove: false)
    @Published var presses = 0
    @Published var textSize = TextSize.normal
}

struct PointerView: View {
    private static let arrow = CGSize(width: 23, height: 25)
    private static let besideArrow: CGFloat = 18
    private static let underArrow: CGFloat = 24
    private static let clear: CGFloat = 8
    private static let widest: CGFloat = 250

    @ObservedObject var look: PointerLook
    let size: CGSize

    static func host(_ look: PointerLook, size: CGSize) -> NSView {
        let host = NSHostingView(rootView: PointerView(look: look, size: size))
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        return host
    }

    static func room(textSize: Double) -> CGSize {
        let scale = textSize / TextSize.normal
        return CGSize(width: besideArrow + widest * scale, height: underArrow + 30 * scale)
    }

    var body: some View {
        ZStack {
            halo
            ripple
            Arrow()
                .fill(Brand.blue)
                .stroke(.white, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                .frame(width: PointerView.arrow.width, height: PointerView.arrow.height)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .offset(x: PointerView.arrow.width / 2, y: PointerView.arrow.height / 2)
            label
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }

    private var halo: some View {
        Circle()
            .fill(RadialGradient(colors: [Brand.blue.opacity(0.45), Brand.blue.opacity(0)], center: .center, startRadius: 4, endRadius: 34))
            .frame(width: 68, height: 68)
            .offset(x: 7, y: 8)
    }

    private var ripple: some View {
        Circle()
            .strokeBorder(Brand.blue, lineWidth: 3)
            .frame(width: 60, height: 60)
            .phaseAnimator(Ripple.allCases, trigger: look.presses) { circle, phase in
                circle.scaleEffect(phase == .wide ? 1 : 0.25).opacity(phase == .tight ? 1 : 0)
            } animation: { phase in
                phase == .wide ? .easeOut(duration: 0.4) : .linear(duration: 0.01)
            }
    }

    private var label: some View {
        let scale = look.textSize / TextSize.normal
        let across = look.side.isLeft ? PointerView.clear : PointerView.besideArrow
        let down = look.side.isAbove ? PointerView.clear : PointerView.underArrow
        let width = size.width / 2 - across
        let height = size.height / 2 - down
        return Text(look.label)
            .font(.system(size: 12 * scale, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 10 * scale)
            .padding(.vertical, 5 * scale)
            .background(Brand.blue, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
            .frame(maxWidth: PointerView.widest * scale, alignment: look.side.isLeft ? .trailing : .leading)
            .frame(
                width: width, height: height,
                alignment: Alignment(
                    horizontal: look.side.isLeft ? .trailing : .leading, vertical: look.side.isAbove ? .bottom : .top))
            .offset(
                x: (across + width / 2) * (look.side.isLeft ? -1 : 1),
                y: (down + height / 2) * (look.side.isAbove ? -1 : 1))
    }
}

private enum Ripple: CaseIterable { case rest, tight, wide }

private struct Arrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: rect.origin)
        for (x, y) in [(0.3, 1.0), (0.5, 0.6), (1.0, 0.44)] {
            path.addLine(to: CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y))
        }
        path.closeSubpath()
        return path
    }
}
