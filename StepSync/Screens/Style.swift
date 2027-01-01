import SwiftUI
import UIKit

extension Color {
    init(_ c: Color3) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let night = Color(hex: 0x0b0724)
    static let edge = Color(hex: 0x0d0620)
    static let panel = Color(hex: 0x251547)
    static let raised = Color(hex: 0x43298a)
    static let low = Color(hex: 0x170a30)
    static let soft = Color(hex: 0xc9b8f0)
    static let gold = Color(hex: 0xffd23f)
    static let bad = Color(hex: 0xff8a98)
    static func foot(_ f: Foot) -> Color { f == .left ? Color(hex: 0xff4a5e) : Color(hex: 0x34d8f2) }
}
extension Font {
    /// For titles, buttons and numbers. The letters are as wide as they are high,
    /// so they stay the same size for everyone.
    /// Without ligatures, which squeeze “fi” into one letter.
    static func big(_ size: CGFloat) -> Font {
        let plain: [UIFontDescriptor.FeatureKey: Int] = [.type: kLigaturesType, .selector: kCommonLigaturesOffSelector]
        return Font(UIFont(descriptor: UIFontDescriptor(fontAttributes: [.name: "PressStart2P-Regular", .featureSettings: [plain]]), size: size))
    }
    static func text(_ size: CGFloat) -> Font { .custom("Jersey10-Regular", size: size) }
}
extension Level {
    var color: Color { [Color(hex: 0x54d97a), .foot(.right), Color(hex: 0xff9430), .foot(.left)][index] }
}
extension View {
    /// A dark line all around, with the corners left out like on a sprite.
    func framed(_ color: Color = .edge, _ width: CGFloat = 4) -> some View {
        background {
            Rectangle().fill(color).padding(.horizontal, -width)
            Rectangle().fill(color).padding(.vertical, -width)
        }
    }
    /// A raised plate, like the tiles of the game.
    func plate(_ color: Color = .panel, top: Color = .raised, bottom: Color? = nil, lift: CGFloat = 4, foot: CGFloat = 4) -> some View {
        background {
            color.overlay(alignment: .top) { top.frame(height: lift) }.overlay(alignment: .bottom) { bottom?.frame(height: foot) }
        }
        .framed()
    }
    /// Words in the open get a dark line, so that they can be read on any street.
    func outlined(_ color: Color = .edge, _ width: CGFloat = 2, drop: CGFloat = 0) -> some View {
        shadow(color: color, radius: 0, x: width).shadow(color: color, radius: 0, x: -width).shadow(color: color, radius: 0, y: width).shadow(color: color, radius: 0, y: -width).shadow(color: color, radius: 0, y: drop)
    }
    /// Tells the scene where the words at the bottom begin.
    func begins(_ shot: Show.Shot) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { Director.shared.show.low[shot] = Float($0) }
    }
    /// The bottom of a screen gets darker, for words and buttons.
    func based() -> some View {
        background { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Color(hex: 0x0b051e).opacity(0.82), location: 0.44)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -60).ignoresSafeArea() }
    }
    /// A dark sheet over the street, for lists.
    func sheeted(_ strength: Double = 0.9) -> some View { background { Color(hex: 0x0d0622).opacity(strength).ignoresSafeArea() } }
}

// MARK: - Buttons

/// Goes down under the finger, like a key.
struct Key: ButtonStyle {
    enum Kind { case gold, violet }
    var kind = Kind.gold
    var height: CGFloat = 62
    @Environment(\.isEnabled) private var on
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed, gold = kind == .gold
        configuration.label.foregroundStyle(gold ? Color(hex: 0x2b0f2e) : .white)
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: height - 10).padding(.top, down ? 8 : 2).padding(.bottom, down ? 2 : 8)
            .background {
                (gold ? Color.gold : Color(hex: 0x6a3cf0))
                    .overlay(alignment: .top) { (down ? Color(hex: gold ? 0xc06a10 : 0x2f1478) : Color(hex: gold ? 0xfff3b0 : 0xa98cff)).frame(height: down ? 6 : 5) }
                    .overlay(alignment: .bottom) { if !down { Color(hex: gold ? 0xe8901c : 0x43209c).frame(height: 8) } }
            }
            .framed().saturation(on ? 1 : 0.2).brightness(on ? 0 : -0.25).contentShape(.rect)
    }
}
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.brightness(configuration.isPressed ? 0.25 : 0).contentShape(.rect) }
}

struct MainButton: View {
    var title: String
    var kind = Key.Kind.gold
    var size: CGFloat = 20
    var height: CGFloat = 62
    var action: () -> Void
    init(_ title: String, _ kind: Key.Kind = .gold, size: CGFloat = 20, height: CGFloat = 62, action: @escaping () -> Void) { (self.title, self.kind, self.size, self.height, self.action) = (title, kind, size, height, action) }
    var body: some View {
        Button(action: action) { Text(title).font(.big(size)).lineLimit(1).minimumScaleFactor(0.55) }.buttonStyle(Key(kind: kind, height: height))
    }
}
/// A small square button with a picture.
struct Tool: View {
    var icon: Icon.Name
    var label: String
    var on = false
    var badge: String?
    var action: () -> Void
    init(_ icon: Icon.Name, _ label: String, on: Bool = false, badge: String? = nil, action: @escaping () -> Void) { (self.icon, self.label, self.on, self.badge, self.action) = (icon, label, on, badge, action) }
    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Icon(icon).fill(on ? Color.gold : .white).frame(width: 24, height: 24).frame(width: 46, height: 46).plate(top: .raised, bottom: .low, lift: 3)
                .overlay(alignment: .bottom) { if let badge { Text(badge).font(.text(17)).foregroundStyle(Color(hex: 0x2b0f2e)).padding(.horizontal, 5).frame(minWidth: 22, minHeight: 18).background(Color.gold).framed(.edge, 2).offset(y: 11) } }
        }
        .buttonStyle(Press()).accessibilityLabel(label)
    }
}
/// A word on a plate.
struct Chip: View {
    var title: String
    var icon: Icon.Name?
    var tone: Color?
    var on = false
    var wide = true
    var action: () -> Void
    init(_ title: String, icon: Icon.Name? = nil, tone: Color? = nil, on: Bool = false, wide: Bool = true, action: @escaping () -> Void) { (self.title, self.icon, self.tone, self.on, self.wide, self.action) = (title, icon, tone, on, wide, action) }
    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            HStack(spacing: 9) {
                if let tone { tone.frame(width: 14, height: 14) }
                if let icon { Icon(icon).fill(on ? Color(hex: 0x2b0f2e) : .white).frame(width: 20, height: 20) }
                Text(title).font(.text(20)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(on ? Color(hex: 0x2b0f2e) : .white).padding(.horizontal, wide ? 6 : 14).padding(.bottom, 2).frame(maxWidth: wide ? .infinity : nil, minHeight: 46)
            .plate(on ? .white : .panel, top: on ? .white : .raised, bottom: on ? .soft : .low, lift: 3)
        }
        .buttonStyle(Press()).accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// A word that can be tapped.
struct Word: View {
    var title: String
    var size: CGFloat = 20
    var action: () -> Void
    init(_ title: String, size: CGFloat = 20, action: @escaping () -> Void) { (self.title, self.size, self.action) = (title, size, action) }
    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: { Text(title).font(.text(size)).foregroundStyle(Color.gold).lineLimit(1).frame(minHeight: 44) }
        .buttonStyle(Press())
    }
}
/// A few words beside each other, one of them picked.
struct Choice<T: Hashable>: View {
    var options: [(T, String)]
    var picked: T
    var pick: (T) -> Void
    var body: some View { HStack(spacing: 12) { ForEach(options, id: \.0) { value, name in Chip(name, on: picked == value) { pick(value) } } } }
}

/// The top of every screen but the first.
struct Header<Side: View>: View {
    var title: String
    @ViewBuilder var side: Side
    var body: some View {
        HStack(spacing: 18) {
            Tool(.back, "Back") { Director.shared.back() }
            Text(title).font(.big(17)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            side
        }
        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 16)
    }
}
extension Header where Side == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

// MARK: - Small things

struct Logo: View {
    var size: CGFloat = 33
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.24) {
            line("STEP", .foot(.left), Color(hex: 0xa3142c))
            line("SYNC", .foot(.right), Color(hex: 0x0d7f9c)).padding(.leading, size * 1.05)
        }
        .accessibilityElement().accessibilityLabel("Step Sync").accessibilityAddTraits(.isHeader)
    }
    private func line(_ word: String, _ color: Color, _ deep: Color) -> some View {
        let k = size / 33
        return Text(word).font(.big(size)).tracking(-0.04 * size).foregroundStyle(color).shadow(color: deep, radius: 0, y: 3 * k).outlined(.edge, 3 * k, drop: 2 * k).fixedSize()
    }
}
/// How demanding a song is.
struct Flames: View {
    var count: Int
    var size: CGFloat = 18
    var rest = true
    static let colors: [Color] = [Color(hex: 0x54d97a), .gold, Color(hex: 0xff9430), Color(hex: 0xff4a4a)]
    var body: some View {
        HStack(spacing: 1) { ForEach(0..<(rest ? 4 : count), id: \.self) { i in Icon(.flame).fill(i < count ? Self.colors[min(3, max(0, count - 1))] : Color(hex: 0x5a4788)).frame(width: size, height: size) } }
            .accessibilityElement().accessibilityLabel("Difficulty \(count) of 4")
    }
}
struct Stars: View {
    var count: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: size * 0.15) { ForEach(0..<3, id: \.self) { i in Icon(.star).fill(i < count ? Color.gold : Color(hex: 0x5a4788)).frame(width: size, height: size) } }
            .accessibilityElement().accessibilityLabel("\(count) of 3 stars")
    }
}

/// Pictures cut out of the sheets in the `Art` folder.
@MainActor
enum Pictures {
    private static let covers = UIImage(contentsOfFile: Art.folder.appending(path: "covers.png").path)?.cgImage
    private static let wear = UIImage(contentsOfFile: Art.folder.appending(path: "wear.png").path)?.cgImage
    private static var kept: [String: Image] = [:]
    private static func cut(_ sheet: CGImage?, _ name: String, _ r: CGRect) -> Image {
        if let image = kept[name] { return image }
        let image = sheet?.cropping(to: r).map { Image(decorative: $0, scale: 1).interpolation(.none).resizable() } ?? Image(systemName: "questionmark").resizable()
        kept[name] = image
        return image
    }
    private static func cover(at n: Int) -> Image { cut(covers, "cover\(n)", CGRect(x: 48 * (n % 8), y: 48 * (n / 8), width: 48, height: 48)) }
    private static let places: [String: Int] = Dictionary(uniqueKeysWithValues: Library.shared.bundled.enumerated().map { ($1.id, $0) })
    /// Every bundled song has a cover of its own, the others show their giant.
    static func cover(_ s: Song) -> Image { cover(at: places[s.id] ?? 48 + s.world.index) }
    static func giant(_ w: World) -> Image { cover(at: 48 + w.index) }
    /// A shoe from above.
    static func shoe(_ id: String) -> Image {
        let n = Shoes.index(id)
        return cut(wear, "shoe\(n)", CGRect(x: 64 * n, y: 0, width: 64, height: 96))
    }
}
struct Cover: View {
    var song: Song
    var size: CGFloat = 64
    var body: some View { Pictures.cover(song).frame(width: size, height: size).accessibilityHidden(true) }
}
struct ShoePicture: View {
    var id: String
    var width: CGFloat
    var body: some View { Pictures.shoe(id).frame(width: width, height: width * 1.5).accessibilityHidden(true) }
}

/// A bar made of blocks.
struct Meter: View {
    var value: Double
    var color = Color.gold
    var height: CGFloat = 14
    var body: some View {
        let share = CGFloat(min(1, max(0, value)))
        Color.low.overlay(alignment: .leading) {
            GeometryReader { g in
                // It grows by whole dots.
                color.overlay(alignment: .top) { Color.white.opacity(0.35).frame(height: max(2, height / 5)) }.frame(width: (g.size.width * share / 4).rounded() * 4)
            }
        }
        .frame(height: height).framed(.edge, 3).accessibilityHidden(true)
    }
}
struct Rule: View {
    var body: some View { Color.raised.frame(height: 3) }
}

extension Save.Settings.Input {
    var words: String { self == .feet ? "your feet" : "your fingers" }
    var icon: Icon.Name { self == .feet ? .camera : .touch }
}
