import SwiftUI

/// Flat vector art for the Halloween visitors (SwiftUI shapes, no image files), after the web's
/// components/halloween/sprites.tsx, in the InFocus Halloween 2026 Package colors.
enum HalloweenArt {
    static let pumpkin = Color(hex: 0xFF7A1A)
    static let pumpkinDeep = Color(hex: 0xB4440A)
    static let stem = Color(hex: 0x3F6B2A)
    static let purple = Color(hex: 0x9B5CFF)
    static let candyColors: [Color] = [Color(hex: 0x9B5CFF), Color(hex: 0xFF7A1A), Color(hex: 0x3DBE6B), Color(hex: 0xF2C14E)]
    /// Bats and the cat: dark on light, a dusky violet on dark so they still show on Ink.
    static let shadow = Color.dynamic(dark: 0x5B4E73, light: 0x1B1820)
    static let ghost = Color(hex: 0xF4F1FA)
    static let ghostLine = Color.dynamic(dark: 0xF4F1FA, light: 0xB9B3C6)
    static let web = Color.dynamic(dark: 0x8A918C, light: 0x8F9692)
    static let eyes = Color(hex: 0xF2C14E)
}

/// A jack-o'-lantern; `smashed` splits it flat.
struct PumpkinArt: View {
    var smashed = false

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            if smashed {
                ZStack {
                    ForEach(0..<5, id: \.self) { index in
                        Ellipse().fill(index.isMultiple(of: 2) ? HalloweenArt.pumpkin : HalloweenArt.pumpkinDeep)
                            .frame(width: w * 0.34, height: h * 0.22)
                            .rotationEffect(.degrees(Double(index) * 37))
                            .position(x: w * (0.18 + Double(index) * 0.16), y: h * (index.isMultiple(of: 2) ? 0.8 : 0.7))
                    }
                }
            } else {
                ZStack {
                    Capsule().fill(HalloweenArt.stem).frame(width: w * 0.12, height: h * 0.22)
                        .rotationEffect(.degrees(12)).position(x: w * 0.53, y: h * 0.12)
                    Ellipse().fill(HalloweenArt.pumpkinDeep).frame(width: w * 0.5, height: h * 0.8).position(x: w * 0.3, y: h * 0.58)
                    Ellipse().fill(HalloweenArt.pumpkinDeep).frame(width: w * 0.5, height: h * 0.8).position(x: w * 0.7, y: h * 0.58)
                    Ellipse().fill(HalloweenArt.pumpkin).frame(width: w * 0.56, height: h * 0.84).position(x: w * 0.5, y: h * 0.58)
                    // Face.
                    PeakTriangle().fill(Color(hex: 0x2A1606)).frame(width: w * 0.16, height: h * 0.16).position(x: w * 0.36, y: h * 0.46)
                    PeakTriangle().fill(Color(hex: 0x2A1606)).frame(width: w * 0.16, height: h * 0.16).position(x: w * 0.64, y: h * 0.46)
                    Path { path in
                        path.move(to: CGPoint(x: w * 0.28, y: h * 0.66))
                        path.addLine(to: CGPoint(x: w * 0.38, y: h * 0.74))
                        path.addLine(to: CGPoint(x: w * 0.46, y: h * 0.68))
                        path.addLine(to: CGPoint(x: w * 0.54, y: h * 0.76))
                        path.addLine(to: CGPoint(x: w * 0.62, y: h * 0.68))
                        path.addLine(to: CGPoint(x: w * 0.72, y: h * 0.66))
                        path.addQuadCurve(to: CGPoint(x: w * 0.28, y: h * 0.66), control: CGPoint(x: w * 0.5, y: h * 0.92))
                        path.closeSubpath()
                    }
                    .fill(Color(hex: 0x2A1606))
                }
            }
        }
        .aspectRatio(1.15, contentMode: .fit)
    }
}

/// A wrapped sweet, twisted at both ends.
struct CandyArt: View {
    let variant: Int

    var body: some View {
        let color = HalloweenArt.candyColors[variant % HalloweenArt.candyColors.count]
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: w * 0.3, y: h * 0.5))
                    path.addLine(to: CGPoint(x: 0, y: h * 0.15))
                    path.addLine(to: CGPoint(x: 0, y: h * 0.85))
                    path.closeSubpath()
                    path.move(to: CGPoint(x: w * 0.7, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w, y: h * 0.15))
                    path.addLine(to: CGPoint(x: w, y: h * 0.85))
                    path.closeSubpath()
                }
                .fill(color.opacity(0.8))
                Circle().fill(color).frame(width: h * 0.8).position(x: w / 2, y: h / 2)
                Capsule().fill(Color.white.opacity(0.7)).frame(width: h * 0.14, height: h * 0.5)
                    .rotationEffect(.degrees(30)).position(x: w * 0.47, y: h * 0.42)
            }
        }
        .aspectRatio(2, contentMode: .fit)
    }
}

/// A bat with its wings at `flap` (−1 up to 1 down).
struct BatArt: View {
    var flap: Double = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let tip = h * (0.2 + 0.3 * (flap + 1) / 2)
            ZStack {
                Path { path in
                    // Left wing.
                    path.move(to: CGPoint(x: w * 0.42, y: h * 0.5))
                    path.addLine(to: CGPoint(x: 0, y: tip))
                    path.addQuadCurve(to: CGPoint(x: w * 0.2, y: h * 0.62), control: CGPoint(x: w * 0.12, y: h * 0.5))
                    path.addQuadCurve(to: CGPoint(x: w * 0.42, y: h * 0.66), control: CGPoint(x: w * 0.3, y: h * 0.56))
                    path.closeSubpath()
                    // Right wing.
                    path.move(to: CGPoint(x: w * 0.58, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w, y: tip))
                    path.addQuadCurve(to: CGPoint(x: w * 0.8, y: h * 0.62), control: CGPoint(x: w * 0.88, y: h * 0.5))
                    path.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.66), control: CGPoint(x: w * 0.7, y: h * 0.56))
                    path.closeSubpath()
                }
                .fill(HalloweenArt.shadow)
                Ellipse().fill(HalloweenArt.shadow).frame(width: w * 0.2, height: h * 0.44).position(x: w / 2, y: h * 0.56)
                PeakTriangle().fill(HalloweenArt.shadow).frame(width: w * 0.06, height: h * 0.16).position(x: w * 0.46, y: h * 0.3)
                PeakTriangle().fill(HalloweenArt.shadow).frame(width: w * 0.06, height: h * 0.16).position(x: w * 0.54, y: h * 0.3)
                Circle().fill(HalloweenArt.eyes).frame(width: h * 0.07).position(x: w * 0.47, y: h * 0.46)
                Circle().fill(HalloweenArt.eyes).frame(width: h * 0.07).position(x: w * 0.53, y: h * 0.46)
            }
        }
        .aspectRatio(2, contentMode: .fit)
    }
}

/// A black cat walking right, tail up.
struct CatArt: View {
    var step: Double = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let swing = step * 14
            ZStack {
                // Tail.
                Path { path in
                    path.move(to: CGPoint(x: w * 0.2, y: h * 0.5))
                    path.addQuadCurve(to: CGPoint(x: w * 0.08, y: h * 0.06), control: CGPoint(x: 0, y: h * 0.4))
                }
                .stroke(HalloweenArt.shadow, style: StrokeStyle(lineWidth: h * 0.09, lineCap: .round))
                // Legs.
                ForEach([0.26, 0.36, 0.62, 0.72], id: \.self) { x in
                    let forward = x == 0.26 || x == 0.62
                    Capsule().fill(HalloweenArt.shadow).frame(width: w * 0.06, height: h * 0.36)
                        .rotationEffect(.degrees(forward ? swing : -swing), anchor: .top)
                        .position(x: w * x, y: h * 0.78)
                }
                // Body, head, ears.
                Ellipse().fill(HalloweenArt.shadow).frame(width: w * 0.62, height: h * 0.36).position(x: w * 0.48, y: h * 0.56)
                Circle().fill(HalloweenArt.shadow).frame(width: h * 0.4).position(x: w * 0.8, y: h * 0.38)
                PeakTriangle().fill(HalloweenArt.shadow).frame(width: h * 0.14, height: h * 0.18).position(x: w * 0.74, y: h * 0.18)
                PeakTriangle().fill(HalloweenArt.shadow).frame(width: h * 0.14, height: h * 0.18).position(x: w * 0.86, y: h * 0.18)
                Circle().fill(HalloweenArt.eyes).frame(width: h * 0.08).position(x: w * 0.78, y: h * 0.36)
                Circle().fill(HalloweenArt.eyes).frame(width: h * 0.08).position(x: w * 0.87, y: h * 0.36)
            }
        }
        .aspectRatio(1.6, contentMode: .fit)
    }
}

/// A little ghost with a wavy hem.
struct GhostArt: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let shape = Path { path in
                path.move(to: CGPoint(x: 0, y: h * 0.45))
                path.addArc(center: CGPoint(x: w / 2, y: h * 0.45), radius: w / 2, startAngle: .degrees(180), endAngle: .degrees(0),
                            clockwise: false)
                path.addLine(to: CGPoint(x: w, y: h))
                for index in stride(from: 3, through: 0, by: -1) {
                    let x = w * CGFloat(index) / 4
                    path.addQuadCurve(to: CGPoint(x: x, y: h), control: CGPoint(x: x + w / 8, y: h * 0.84))
                }
                path.closeSubpath()
            }
            ZStack {
                shape.fill(HalloweenArt.ghost)
                shape.stroke(HalloweenArt.ghostLine, lineWidth: 1)
                Ellipse().fill(Color(hex: 0x1B1820)).frame(width: w * 0.14, height: h * 0.16).position(x: w * 0.36, y: h * 0.4)
                Ellipse().fill(Color(hex: 0x1B1820)).frame(width: w * 0.14, height: h * 0.16).position(x: w * 0.64, y: h * 0.4)
                Ellipse().fill(Color(hex: 0x1B1820)).frame(width: w * 0.16, height: h * 0.12).position(x: w * 0.5, y: h * 0.58)
            }
        }
        .aspectRatio(0.85, contentMode: .fit)
    }
}

/// A cobweb in the top-left corner of Home (still).
struct CobwebArt: View {
    static let size: CGFloat = 64

    var body: some View {
        let s = Self.size
        Path { path in
            // Spokes from the corner.
            for angle in stride(from: 0.0, through: 90.0, by: 22.5) {
                let radians = angle * .pi / 180
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: cos(radians) * s, y: sin(radians) * s))
            }
            // Sagging rings.
            for ring in [0.35, 0.6, 0.85] {
                let r = s * ring
                var previous = CGPoint(x: r, y: 0)
                path.move(to: previous)
                for angle in stride(from: 22.5, through: 90.0, by: 22.5) {
                    let radians = angle * .pi / 180
                    let next = CGPoint(x: cos(radians) * r, y: sin(radians) * r)
                    let mid = CGPoint(x: (previous.x + next.x) / 2 * 0.86, y: (previous.y + next.y) / 2 * 0.86)
                    path.addQuadCurve(to: next, control: mid)
                    previous = next
                }
            }
        }
        .stroke(HalloweenArt.web.opacity(0.7), lineWidth: 0.8)
        .frame(width: s, height: s)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Point up.
struct PeakTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
