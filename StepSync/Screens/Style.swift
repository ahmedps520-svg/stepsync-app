import SwiftUI

extension Color {
    static let leftFoot = Color(red: 0.16, green: 0.85, blue: 1.0)
    static let rightFoot = Color(red: 1.0, green: 0.24, blue: 0.62)
    static let gold = Color(red: 1.0, green: 0.80, blue: 0.28)
    static let mint = Color(red: 0.35, green: 1.0, blue: 0.68)
    static let ink = Color(red: 0.05, green: 0.03, blue: 0.13)
}
extension ShapeStyle where Self == LinearGradient {
    static var sync: LinearGradient { LinearGradient(colors: [.leftFoot, Color(red: 0.55, green: 0.38, blue: 1.0), .rightFoot], startPoint: .leading, endPoint: .trailing) }
}
extension Font {
    /// The wide, heavy letters of the game.
    static func wide(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font { .system(size: size, weight: weight).width(.expanded) }
}

extension View {
    /// A dark pane of glass over the 3D scene.
    func panel(_ radius: CGFloat = 22, tint: Color = .ink, strength: Double = 0.55) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(tint.opacity(strength)))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
    }
    func glow(_ color: Color, _ radius: CGFloat = 14) -> some View { shadow(color: color.opacity(0.75), radius: radius) }
}

/// Gives way under the finger.
struct Press: ButtonStyle {
    var depth = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? depth : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.spring(duration: 0.22, bounce: 0.45), value: configuration.isPressed)
            .contentShape(.rect)
    }
}

/// The big colorful button.
struct BigButton: View {
    var title: String
    var symbol: String?
    var style = AnyShapeStyle(.sync)
    var text = Color.white
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let symbol { Image(systemName: symbol).font(.system(size: 20, weight: .black)) }
                Text(title).font(.wide(19)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background {
                Capsule().fill(style)
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.42), .clear], startPoint: .top, endPoint: .center)).padding(3).blendMode(.plusLighter)
                Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1.5)
            }
            .shadow(color: Color(red: 0.5, green: 0.3, blue: 1).opacity(0.55), radius: 18, y: 6)
        }
        .buttonStyle(Press())
    }
}

struct RoundButton: View {
    var symbol: String
    var label: String
    var size: CGFloat = 46
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(.white).frame(width: size, height: size).panel(size / 2)
        }
        .buttonStyle(Press(depth: 0.88)).accessibilityLabel(label)
    }
}

/// The top of every screen but the first.
struct Header<Extra: View>: View {
    var title: String
    @ViewBuilder var extra: Extra
    var body: some View {
        HStack(spacing: 12) {
            RoundButton(symbol: "chevron.left", label: "Back") { Director.shared.back() }
            Text(title).font(.wide(24)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            extra
        }
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 10)
    }
}
extension Header where Extra == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

struct Stars: View {
    var count: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: size * 0.14) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: "star.fill").font(.system(size: size, weight: .black)).foregroundStyle(i < count ? Color.gold : .white.opacity(0.18)).shadow(color: i < count ? .gold.opacity(0.7) : .clear, radius: 5)
            }
        }
        .accessibilityElement().accessibilityLabel("\(count) of 3 stars")
    }
}

/// A cover drawn from the name of the song and the colors of its world.
struct Cover: View {
    var song: Song
    var size: CGFloat = 58
    var body: some View {
        let look = song.world.look
        Canvas { c, box in
            var dice = Dice(song.id)
            let w = box.width, h = box.height
            func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * dice.roll() }
            let colors = [Color(look.left), Color(look.right), Color(look.accent), Color(look.sun)]
            c.fill(Path(CGRect(origin: .zero, size: box)), with: .linearGradient(Gradient(colors: [Color(look.middle * 2.2), Color(look.low)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            c.blendMode = .plusLighter
            switch dice.pick(4) {
            case 0:  // a sun behind bars
                let s = w * r(0.5, 0.7), y = h * 0.28
                c.fill(Path(ellipseIn: CGRect(x: (w - s) / 2, y: y, width: s, height: s)), with: .linearGradient(Gradient(colors: [colors[3], colors[1]]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: y + s)))
                c.blendMode = .normal
                for i in 0..<5 { c.fill(Path(CGRect(x: 0, y: y + s * (0.45 + 0.12 * Double(i)), width: w, height: h * 0.012 * Double(i + 1))), with: .color(Color(look.middle * 1.6))) }
            case 1:  // rings
                let p = CGPoint(x: w * r(0.25, 0.75), y: h * r(0.3, 0.7))
                for i in 1...7 {
                    let s = w * 0.19 * Double(i)
                    c.stroke(Path(ellipseIn: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s)), with: .color(colors[i % 3].opacity(0.9)), lineWidth: w * 0.035)
                }
            case 2:  // bars of sound
                for i in 0..<9 {
                    let t = h * r(0.15, 0.85), x = w * (Double(i) + 0.5) / 9
                    c.fill(Path(roundedRect: CGRect(x: x - w * 0.035, y: (h - t) / 2, width: w * 0.07, height: t), cornerRadius: w * 0.035), with: .linearGradient(Gradient(colors: [colors[0], colors[1]]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
                }
            default:  // triangles
                for i in 0..<6 {
                    let p = CGPoint(x: w * r(0, 1), y: h * r(0, 1)), s = w * r(0.25, 0.6), a = r(0, 6)
                    var t = Path()
                    t.addLines((0..<3).map { CGPoint(x: p.x + cos(a + Double($0) * 2.094) * s, y: p.y + sin(a + Double($0) * 2.094) * s) })
                    t.closeSubpath()
                    c.fill(t, with: .color(colors[i % 4].opacity(0.45)))
                }
            }
        }
        .frame(width: size, height: size)
        .overlay { if song.origin == .own { Image(systemName: "music.note").font(.system(size: size * 0.4, weight: .black)).foregroundStyle(.white).shadow(radius: 4) } }
        .clipShape(.rect(cornerRadius: size * 0.24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(.white.opacity(0.28), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

struct Meter: View {
    var value: Double
    var style = AnyShapeStyle(.sync)
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { g in
            Capsule().fill(.white.opacity(0.14))
            Capsule().fill(style).frame(width: max(height, g.size.width * min(1, max(0, value))))
        }
        .frame(height: height)
    }
}

extension Level {
    var color: Color { [Color.mint, .leftFoot, .gold, .rightFoot][index] }
    var text: String { ["Roomy timing, few steps", "The real thing", "Fast feet wanted", "Nobody does this. Right?"][index] }
}
