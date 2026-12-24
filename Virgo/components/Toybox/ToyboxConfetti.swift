// Virgo/components/Toybox/ToyboxConfetti.swift
import SwiftUI

/// Toybox confetti: six fixed outlined candy shapes at fixed unit-space
/// positions, filling whatever frame the consumer gives it. No input and no
/// randomness, so renders are deterministic. Purely decorative — hidden from
/// accessibility and excluded from hit testing.
struct ToyboxConfetti: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let outlineWidth: CGFloat = 2.5

    private struct Piece {
        let candy: ToyboxCandy
        let shape: ToyboxConfettiShape
        let size: CGSize
        let center: UnitPoint
        let rotation: Double
    }

    /// One piece per candy in palette order. Sizes stay 28–44pt so strokes
    /// never stretch with the frame. Centres sit in the outer eighth of the
    /// width on each side, so centred content stays clear, and no closer than
    /// 0.08 to an edge, so shapes never clip in any reasonable frame.
    private static let pieces: [Piece] = [
        Piece(
            candy: .tomato, shape: .circle, size: CGSize(width: 34, height: 34),
            center: UnitPoint(x: 0.11, y: 0.24), rotation: 12
        ),
        Piece(
            candy: .mint, shape: .roundedSquare, size: CGSize(width: 38, height: 38),
            center: UnitPoint(x: 0.09, y: 0.55), rotation: 18
        ),
        Piece(
            candy: .sun, shape: .triangle, size: CGSize(width: 40, height: 40),
            center: UnitPoint(x: 0.89, y: 0.18), rotation: 9
        ),
        Piece(
            candy: .sky, shape: .capsule, size: CGSize(width: 44, height: 28),
            center: UnitPoint(x: 0.91, y: 0.52), rotation: 21
        ),
        Piece(
            candy: .pink, shape: .star, size: CGSize(width: 42, height: 42),
            center: UnitPoint(x: 0.12, y: 0.84), rotation: 15
        ),
        Piece(
            candy: .grape, shape: .ring, size: CGSize(width: 32, height: 32),
            center: UnitPoint(x: 0.88, y: 0.82), rotation: 25
        )
    ]

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        GeometryReader { proxy in
            ZStack {
                ForEach(Self.pieces.indices, id: \.self) { index in
                    let piece = Self.pieces[index]
                    let path = ToyboxConfettiPath(kind: piece.shape)
                    ZStack {
                        path.fill(piece.candy.color, style: FillStyle(eoFill: true))
                        path.stroke(theme.outline, lineWidth: Self.outlineWidth)
                    }
                    .frame(width: piece.size.width, height: piece.size.height)
                    .rotationEffect(.degrees(piece.rotation))
                    .position(
                        x: piece.center.x * proxy.size.width,
                        y: piece.center.y * proxy.size.height
                    )
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

// MARK: - Shapes

private enum ToyboxConfettiShape {
    case circle
    case roundedSquare
    case triangle
    case capsule
    case star
    case ring
}

/// Shared path for the six confetti silhouettes; the ring is an even-odd
/// annulus so `fill` leaves its centre hollow.
private struct ToyboxConfettiPath: Shape {
    let kind: ToyboxConfettiShape

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .circle:
            return Path(ellipseIn: rect)
        case .roundedSquare:
            return Path(
                roundedRect: rect,
                cornerRadius: min(rect.width, rect.height) * 0.22,
                style: .continuous
            )
        case .triangle:
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        case .capsule:
            return Path(
                roundedRect: rect,
                cornerRadius: min(rect.width, rect.height) / 2,
                style: .circular
            )
        case .star:
            return Self.starPath(in: rect)
        case .ring:
            var path = Path(ellipseIn: rect)
            let band = min(rect.width, rect.height) * 0.24
            path.addEllipse(in: rect.insetBy(dx: band, dy: band))
            return path
        }
    }

    private static func starPath(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.45
        var path = Path()
        for index in 0..<10 {
            let radius = index.isMultiple(of: 2) ? outer : inner
            let angle = -CGFloat.pi / 2 + CGFloat(index) * .pi / 5
            let point = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}
