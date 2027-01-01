import SwiftUI
import UIKit

extension Color {
    init(_ c: Color3) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
    static let ink = Color(World.Look.ink)
}
extension World.Look {
    var sheet: Color { Color(paper) }
    /// A little darker than the tiles, so that words stay easy to read.
    func words(_ foot: Foot) -> Color { Color(color(foot) * 0.82 + Self.ink * 0.18) }
}
extension Font {
    static func plain(_ size: CGFloat) -> Font { .custom("FamiljenGrotesk-Regular", size: size) }
    static func strong(_ size: CGFloat) -> Font { .custom("FamiljenGrotesk-Bold", size: size) }
}
extension View {
    /// Large words sit a little tighter.
    func title(_ size: CGFloat) -> some View { font(.strong(size)).tracking(-0.03 * size).lineSpacing(-0.1 * size).fixedSize(horizontal: false, vertical: true) }
    /// Tells the printed scene where the words at the bottom begin.
    func begins(_ shot: Show.Shot) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { Director.shared.show.low[shot] = Float($0) }
    }
}

/// The pictures of soles, cut out of whatever color they get.
@MainActor
enum Pictures {
    nonisolated static let folder = Bundle.main.resourceURL!.appending(path: "Prints")
    private static var kept: [String: Image] = [:]
    static func sole(_ id: String) -> Image {
        if let image = kept[id] { return image }
        let image = UIImage(contentsOfFile: folder.appending(path: "sole-\(id).png").path).map { Image(uiImage: $0.withRenderingMode(.alwaysTemplate)) } ?? Image(systemName: "shoe.fill")
        kept[id] = image
        return image
    }
}
struct Sole: View {
    var id: String
    var width: CGFloat
    var foot = Foot.left
    var body: some View {
        Pictures.sole(id).resizable().interpolation(.high).frame(width: width, height: width * 2.6).scaleEffect(x: foot == .left ? 1 : -1).accessibilityHidden(true)
    }
}

/// Gives way under the finger, like a key.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.offset(y: configuration.isPressed ? 2 : 0).opacity(configuration.isPressed ? 0.75 : 1).contentShape(.rect)
    }
}

/// The one thing to do on a screen is filled, everything else has a line.
struct MainButton: View {
    var title: String
    var filled = true
    var action: () -> Void
    init(_ title: String, filled: Bool = true, action: @escaping () -> Void) { (self.title, self.filled, self.action) = (title, filled, action) }
    var body: some View {
        Button(action: action) {
            Text(title).font(.strong(20)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 12)
                .foregroundStyle(filled ? Color.white : .ink).frame(maxWidth: .infinity, minHeight: 58)
                .background { if filled { RoundedRectangle(cornerRadius: 6).fill(Color.ink) } else { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink, lineWidth: 2.5) } }
        }
        .buttonStyle(Press())
    }
}
/// A word that can be tapped.
struct Word: View {
    var title: String
    var strong = false
    var line = false
    var size: CGFloat = 17
    var action: () -> Void
    init(_ title: String, strong: Bool = false, line: Bool = false, size: CGFloat = 17, action: @escaping () -> Void) { (self.title, self.strong, self.line, self.size, self.action) = (title, strong, line, size, action) }
    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Text(title).font(strong ? .strong(size) : .plain(size)).lineLimit(1)
                .overlay(alignment: .bottom) { if line { Rectangle().frame(height: 2).offset(y: 2) } }
                .frame(minHeight: 44)
        }
        .buttonStyle(Press())
    }
}

/// The top of every screen but the first.
struct Header: View {
    var title: String
    var back: () -> Void = { Director.shared.back() }
    var body: some View {
        HStack {
            Word("Back", action: back)
            Spacer(minLength: 16)
            Text(title).font(.strong(21)).tracking(-0.4).lineLimit(1).accessibilityAddTraits(.isHeader)
        }
        .frame(height: 48).padding(.horizontal, 24).padding(.top, 8)
    }
}
struct Rule: View {
    var body: some View { Rectangle().fill(Color.ink).frame(height: 2) }
}

struct Stars: View {
    var count: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: size * 0.18) {
            ForEach(0..<3, id: \.self) { i in Image(systemName: i < count ? "star.fill" : "star").font(.system(size: size, weight: .bold)).opacity(i < count ? 1 : 0.35) }
        }
        .accessibilityElement().accessibilityLabel("\(count) of 3 stars")
    }
}

/// Every song gets its own cover: a sole, printed large on a colored square.
struct Cover: View {
    var song: Song
    var size: CGFloat = 58
    private static func number(_ text: String) -> UInt32 {
        var a: UInt32 = 2_166_136_261
        for c in text.utf16 { a = (a ^ UInt32(c)) &* 16_777_619 }
        a ^= a >> 15
        return a &* 0x2c1b_3c6d
    }
    var body: some View {
        let n = Self.number(song.id), look = song.world.look, k = size / 58
        let pairs: [(Color3, Color3)] = [(look.left, look.paper), (look.right, look.paper), (look.left, World.Look.ink), (World.Look.ink, look.paper), (look.right, World.Look.ink), (World.Look.ink, look.left)]
        let (ground, ink) = pairs[Int(n % 6)]
        Color(ground).frame(width: size, height: size)
            .overlay {
                Sole(id: Shoes.all[Int((n >> 4) % UInt32(Shoes.all.count))].id, width: 62 * k).foregroundStyle(Color(ink))
                    .scaleEffect(0.62 + 0.27 * CGFloat((n >> 14) % 5)).rotationEffect(.degrees(Double((n >> 9) % 12) * 30 + 12))
                    .offset(x: k * (CGFloat((n >> 18) % 5) * 5 - 10), y: k * (CGFloat((n >> 22) % 5) * 7 - 14))
            }
            .clipShape(.rect(cornerRadius: 6)).accessibilityHidden(true)
    }
}

struct Meter: View {
    var value: Double
    var color = Color.ink
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { g in
            RoundedRectangle(cornerRadius: 3).fill(Color.ink.opacity(0.14))
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: max(value > 0.01 ? 4 : 0, g.size.width * min(1, max(0, value))))
        }
        .frame(height: height).accessibilityHidden(true)
    }
}

/// A few words beside each other, one of them picked.
struct Choice<T: Hashable>: View {
    var options: [(T, String)]
    var picked: T
    var pick: (T) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, name in
                Button {
                    Haptics.select()
                    pick(value)
                } label: {
                    Text(name).font(.strong(16)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4)
                        .foregroundStyle(picked == value ? Color.white : .ink).frame(maxWidth: .infinity, minHeight: 46).background(picked == value ? Color.ink : .clear)
                }
                .buttonStyle(.plain).accessibilityAddTraits(picked == value ? .isSelected : [])
            }
        }
        .clipShape(.rect(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink, lineWidth: 2.5))
    }
}

extension Save.Settings.Input {
    var words: String { self == .feet ? "your feet" : "your fingers" }
}
