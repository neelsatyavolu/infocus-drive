import SwiftUI

/// Flat vector art for the Christmas visitors (SwiftUI shapes, no image files), after the web's
/// components/christmas/sprites.tsx, in the InFocus Christmas 2026 Package colors.
enum ChristmasArt {
    static let holly = Color(hex: 0x0A6B3C)
    static let hollyBright = Color(hex: 0x23A05C)
    static let scarlet = Color(hex: 0xD42B2B)
    static let gold = Color(hex: 0xF2C14E)
    static let snow = Color(hex: 0xF4F6F5)
    static let ginger = Color(hex: 0xB86B2E)
    static let gingerDark = Color(hex: 0x7A421A)
    static let mug = Color(hex: 0xD42B2B)
    static let cocoa = Color(hex: 0x5A3420)
    static let wood = Color(hex: 0x6B3A1E)

    /// Box and ribbon for each present.
    static let gifts: [(box: Color, ribbon: Color)] = [
        (scarlet, gold), (holly, scarlet), (gold, scarlet), (Color(hex: 0xECEFEA), scarlet), (hollyBright, Color(hex: 0xECEFEA))
    ]

    /// Snow and the garland's wire: white on dark, a cool grey on light so it shows.
    static let flake = Color.dynamic(dark: 0xFFFFFF, light: 0x9FB3C8)
    static let wire = Color.dynamic(dark: 0x2E5E43, light: 0x1F5136)
    static let bulbs: [Color] = [scarlet, gold, hollyBright, Color(hex: 0x4FA3E0)]
}

/// A wrapped present with a bow on top.
struct GiftArt: View {
    let variant: Int
    var golden = false

    var body: some View {
        let colors = golden ? (box: ChristmasArt.gold, ribbon: Color(hex: 0xFFF3C4))
                            : ChristmasArt.gifts[variant % ChristmasArt.gifts.count]
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.08).fill(colors.box)
                    .frame(width: w * 0.86, height: h * 0.66)
                    .position(x: w / 2, y: h * 0.62)
                // Lid.
                RoundedRectangle(cornerRadius: w * 0.06).fill(colors.box)
                    .frame(width: w * 0.96, height: h * 0.18)
                    .position(x: w / 2, y: h * 0.33)
                Rectangle().fill(Color.black.opacity(0.12))
                    .frame(width: w * 0.86, height: h * 0.04)
                    .position(x: w / 2, y: h * 0.43)
                // Ribbon.
                Rectangle().fill(colors.ribbon).frame(width: w * 0.16, height: h * 0.84).position(x: w / 2, y: h * 0.54)
                // Bow.
                Ellipse().fill(colors.ribbon).frame(width: w * 0.32, height: h * 0.2)
                    .rotationEffect(.degrees(-25)).position(x: w * 0.36, y: h * 0.17)
                Ellipse().fill(colors.ribbon).frame(width: w * 0.32, height: h * 0.2)
                    .rotationEffect(.degrees(25)).position(x: w * 0.64, y: h * 0.17)
                Circle().fill(colors.ribbon).frame(width: w * 0.14).position(x: w / 2, y: h * 0.22)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// The gingerbread man, mid-run.
struct GingerbreadArt: View {
    var stride: Double = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let swing = stride * 22
            ZStack {
                // Legs.
                Capsule().fill(ChristmasArt.ginger).frame(width: w * 0.22, height: h * 0.36)
                    .rotationEffect(.degrees(18 + swing), anchor: .top).position(x: w * 0.4, y: h * 0.8)
                Capsule().fill(ChristmasArt.ginger).frame(width: w * 0.22, height: h * 0.36)
                    .rotationEffect(.degrees(-18 - swing), anchor: .top).position(x: w * 0.6, y: h * 0.8)
                // Arms.
                Capsule().fill(ChristmasArt.ginger).frame(width: w * 0.5, height: h * 0.16)
                    .rotationEffect(.degrees(-25 - swing)).position(x: w * 0.24, y: h * 0.46)
                Capsule().fill(ChristmasArt.ginger).frame(width: w * 0.5, height: h * 0.16)
                    .rotationEffect(.degrees(25 + swing)).position(x: w * 0.76, y: h * 0.46)
                // Body and head.
                RoundedRectangle(cornerRadius: w * 0.16).fill(ChristmasArt.ginger)
                    .frame(width: w * 0.48, height: h * 0.42).position(x: w / 2, y: h * 0.56)
                Circle().fill(ChristmasArt.ginger).frame(width: w * 0.42).position(x: w / 2, y: h * 0.22)
                // Icing: eyes, smile, buttons.
                Circle().fill(Color.white).frame(width: w * 0.06).position(x: w * 0.43, y: h * 0.19)
                Circle().fill(Color.white).frame(width: w * 0.06).position(x: w * 0.57, y: h * 0.19)
                Capsule().fill(Color.white).frame(width: w * 0.16, height: h * 0.03).position(x: w / 2, y: h * 0.29)
                Circle().fill(ChristmasArt.scarlet).frame(width: w * 0.08).position(x: w / 2, y: h * 0.48)
                Circle().fill(ChristmasArt.hollyBright).frame(width: w * 0.08).position(x: w / 2, y: h * 0.61)
            }
        }
        .aspectRatio(0.8, contentMode: .fit)
    }
}

/// A mug of cocoa with marshmallows and a curl of steam.
struct CocoaArt: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                // Steam.
                Path { path in
                    path.move(to: CGPoint(x: w * 0.36, y: h * 0.3))
                    path.addCurve(to: CGPoint(x: w * 0.4, y: h * 0.02), control1: CGPoint(x: w * 0.24, y: h * 0.2),
                                  control2: CGPoint(x: w * 0.5, y: h * 0.12))
                    path.move(to: CGPoint(x: w * 0.56, y: h * 0.3))
                    path.addCurve(to: CGPoint(x: w * 0.6, y: h * 0.06), control1: CGPoint(x: w * 0.46, y: h * 0.2),
                                  control2: CGPoint(x: w * 0.7, y: h * 0.14))
                }
                .stroke(ChristmasArt.flake.opacity(0.8), style: StrokeStyle(lineWidth: max(1.5, w * 0.04), lineCap: .round))
                // Handle.
                Circle().stroke(ChristmasArt.mug, lineWidth: w * 0.08)
                    .frame(width: w * 0.3).position(x: w * 0.8, y: h * 0.62)
                // Mug.
                RoundedRectangle(cornerRadius: w * 0.1).fill(ChristmasArt.mug)
                    .frame(width: w * 0.66, height: h * 0.6).position(x: w * 0.44, y: h * 0.66)
                Rectangle().fill(Color.white.opacity(0.9))
                    .frame(width: w * 0.66, height: h * 0.07).position(x: w * 0.44, y: h * 0.72)
                // Cocoa and marshmallows.
                Ellipse().fill(ChristmasArt.cocoa).frame(width: w * 0.6, height: h * 0.12).position(x: w * 0.44, y: h * 0.38)
                RoundedRectangle(cornerRadius: 2).fill(Color.white).frame(width: w * 0.13, height: w * 0.11)
                    .position(x: w * 0.34, y: h * 0.36)
                RoundedRectangle(cornerRadius: 2).fill(Color(hex: 0xFFE3E3)).frame(width: w * 0.13, height: w * 0.11)
                    .position(x: w * 0.52, y: h * 0.35)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Santa's sleigh with one reindeer out front, facing right.
struct SleighArt: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                // Harness.
                Path { path in
                    path.move(to: CGPoint(x: w * 0.46, y: h * 0.55))
                    path.addLine(to: CGPoint(x: w * 0.74, y: h * 0.5))
                }
                .stroke(ChristmasArt.gold, lineWidth: max(1, h * 0.04))
                // Reindeer: legs, body, neck, head, antlers, red nose.
                ForEach([0.73, 0.8, 0.86, 0.93], id: \.self) { x in
                    Capsule().fill(ChristmasArt.wood).frame(width: w * 0.018, height: h * 0.26).position(x: w * x, y: h * 0.7)
                }
                Ellipse().fill(Color(hex: 0x8A5A34)).frame(width: w * 0.26, height: h * 0.26).position(x: w * 0.83, y: h * 0.52)
                Capsule().fill(Color(hex: 0x8A5A34)).frame(width: w * 0.04, height: h * 0.26)
                    .rotationEffect(.degrees(30)).position(x: w * 0.95, y: h * 0.36)
                Ellipse().fill(Color(hex: 0x8A5A34)).frame(width: w * 0.08, height: h * 0.14).position(x: w * 0.98, y: h * 0.24)
                Path { path in
                    path.move(to: CGPoint(x: w * 0.96, y: h * 0.18))
                    path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.02))
                    path.move(to: CGPoint(x: w * 0.93, y: h * 0.08))
                    path.addLine(to: CGPoint(x: w * 0.89, y: h * 0.06))
                }
                .stroke(ChristmasArt.wood, style: StrokeStyle(lineWidth: max(1, h * 0.035), lineCap: .round))
                Circle().fill(ChristmasArt.scarlet).frame(width: h * 0.08).position(x: w * 0.995, y: h * 0.27)
                // Runner.
                Path { path in
                    path.move(to: CGPoint(x: w * 0.02, y: h * 0.88))
                    path.addLine(to: CGPoint(x: w * 0.46, y: h * 0.88))
                    path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.7), control: CGPoint(x: w * 0.54, y: h * 0.88))
                }
                .stroke(ChristmasArt.gold, style: StrokeStyle(lineWidth: max(1.5, h * 0.06), lineCap: .round))
                // Sleigh body.
                Path { path in
                    path.move(to: CGPoint(x: w * 0.04, y: h * 0.4))
                    path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.5))
                    path.addQuadCurve(to: CGPoint(x: w * 0.46, y: h * 0.32), control: CGPoint(x: w * 0.5, y: h * 0.44))
                    path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.78))
                    path.addLine(to: CGPoint(x: w * 0.08, y: h * 0.78))
                    path.closeSubpath()
                }
                .fill(ChristmasArt.scarlet)
                // Santa: coat, face, hat with its bobble.
                Circle().fill(ChristmasArt.scarlet).frame(width: h * 0.36).position(x: w * 0.22, y: h * 0.34)
                Circle().fill(Color(hex: 0xF5CBA7)).frame(width: h * 0.2).position(x: w * 0.24, y: h * 0.16)
                Capsule().fill(Color.white).frame(width: h * 0.26, height: h * 0.08).position(x: w * 0.24, y: h * 0.07)
                Circle().fill(Color.white).frame(width: h * 0.08).position(x: w * 0.18, y: h * 0.0)
                // A sack of presents behind him.
                Circle().fill(ChristmasArt.wood).frame(width: h * 0.3).position(x: w * 0.1, y: h * 0.32)
            }
        }
        .aspectRatio(3.2, contentMode: .fit)
    }
}

/// A shooting star with its tail behind it (tail to the left when moving right).
struct ShootingStarArt: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                Capsule().fill(ChristmasArt.gold.opacity(0.35)).frame(width: w * 0.7, height: h * 0.16)
                    .position(x: w * 0.38, y: h * 0.5)
                Capsule().fill(ChristmasArt.gold.opacity(0.6)).frame(width: w * 0.4, height: h * 0.1)
                    .position(x: w * 0.56, y: h * 0.5)
                Image(systemName: "star.fill").resizable().scaledToFit()
                    .foregroundStyle(ChristmasArt.gold)
                    .frame(width: h * 0.8, height: h * 0.8)
                    .position(x: w - h * 0.42, y: h * 0.5)
            }
        }
        .aspectRatio(2.6, contentMode: .fit)
    }
}

/// Santa's hat, for the welcome.
struct SantaHatArt: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: w * 0.12, y: h * 0.8))
                    path.addQuadCurve(to: CGPoint(x: w * 0.86, y: h * 0.18), control: CGPoint(x: w * 0.36, y: h * 0.0))
                    path.addQuadCurve(to: CGPoint(x: w * 0.9, y: h * 0.8), control: CGPoint(x: w * 0.7, y: h * 0.4))
                    path.closeSubpath()
                }
                .fill(ChristmasArt.scarlet)
                Capsule().fill(Color.white).frame(width: w * 0.9, height: h * 0.24).position(x: w * 0.5, y: h * 0.84)
                Circle().fill(Color.white).frame(width: w * 0.22).position(x: w * 0.86, y: h * 0.2)
            }
        }
        .aspectRatio(1.2, contentMode: .fit)
    }
}

/// A string of lights along the top of Home (still; the web's garland under the top bar).
struct GarlandArt: View {
    let width: CGFloat
    static let spacing: CGFloat = 46
    static let height: CGFloat = 18

    var body: some View {
        let count = max(2, Int(width / Self.spacing) + 1)
        let step = width / CGFloat(count - 1)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 2))
                for index in 1..<count {
                    let x = CGFloat(index) * step
                    path.addQuadCurve(to: CGPoint(x: x, y: 2), control: CGPoint(x: x - step / 2, y: 14))
                }
            }
            .stroke(ChristmasArt.wire, lineWidth: 1.5)
            ForEach(0..<(count - 1), id: \.self) { index in
                let x = CGFloat(index) * step + step / 2
                Capsule()
                    .fill(ChristmasArt.bulbs[index % ChristmasArt.bulbs.count])
                    .frame(width: 6, height: 9)
                    .position(x: x, y: 12.5)
            }
        }
        .frame(width: width, height: Self.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Gentle snow: small flakes drifting down and sideways, drawn in one canvas.
struct SnowfallView: View {
    let now: Date
    static let flakes = 36

    var body: some View {
        Canvas { context, size in
            let time = now.timeIntervalSinceReferenceDate
            for index in 0..<Self.flakes {
                let seed = Double(index)
                let speed = 18 + (seed * 7).truncatingRemainder(dividingBy: 22)
                let radius = 1.2 + (seed * 3.7).truncatingRemainder(dividingBy: 2.2)
                let startY = (seed * 97).truncatingRemainder(dividingBy: Double(size.height + 20))
                let y = (startY + time * speed).truncatingRemainder(dividingBy: Double(size.height + 20)) - 10
                let baseX = (seed * 61.8).truncatingRemainder(dividingBy: 100) / 100 * Double(size.width)
                let x = baseX + sin(time * 0.6 + seed) * 14
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.opacity = 0.5 + (seed * 0.13).truncatingRemainder(dividingBy: 0.35)
                context.fill(Path(ellipseIn: rect), with: .color(ChristmasArt.flake))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
