import SwiftUI

/// One line of the settings: what it is, and how it is set.
private struct Line<Value: View>: View {
    var title: String
    @ViewBuilder var value: Value
    var body: some View {
        HStack(spacing: 14) {
            Text(title).font(.plain(18)).frame(maxWidth: .infinity, alignment: .leading)
            value
        }
        .frame(minHeight: 50)
    }
}

struct SettingsView: View {
    @State private var p = Profile.shared
    @State private var store = Store.shared
    @State private var credits = false
    @Environment(\.openURL) private var open
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if credits { CreditsView { credits = false } } else { list }
    }
    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Settings").title(36).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Word("Done", strong: true) { dismiss() }
                }
                .padding(.top, 26).padding(.bottom, 12)

                Line(title: "Play with") { pick([(.feet, "My feet"), (.fingers, "My fingers")], p.save.settings.input) { p.save.settings.input = $0 } }
                Line(title: "Step sounds") { Slider(value: $p.save.settings.effects, in: 0...1).frame(width: 150).accessibilityLabel("Step sounds") }
                Line(title: "Vibration") { flip($p.save.settings.vibration) }
                Line(title: "Less movement") { flip($p.save.settings.calm) }

                head("Camera")
                Line(title: "Camera") { pick([(.rear, "Rear, above my feet"), (.front, "Front, on the floor")], p.save.settings.side) { p.save.settings.side = $0 } }
                Line(title: "Wide picture") { flip($p.save.settings.wide) }
                Line(title: "Sensitivity") { pick([(.low, "Low"), (.normal, "Normal"), (.high, "High")], p.save.settings.sensitivity) { p.save.settings.sensitivity = $0 } }
                Line(title: "Camera delay, \(ms(p.save.settings.cameraOffset))") { Word("Measure again", strong: true, line: true) { p.save.settings.cameraOffset = 0 } }
                Text("The camera sees a step a little after you hear the music. The game measures this while you play.").font(.plain(15))

                head("Fingers")
                Line(title: "Delay, \(ms(p.save.settings.fingerOffset))") {
                    HStack(spacing: 6) {
                        Word("Less", strong: true, line: true) { p.save.settings.fingerOffset = max(-0.15, p.save.settings.fingerOffset - 0.01) }.padding(.trailing, 14)
                        Word("More", strong: true, line: true) { p.save.settings.fingerOffset = min(0.15, p.save.settings.fingerOffset + 0.01) }
                    }
                }
                Text("Choose more if taps that feel right are called late, for example with wireless headphones.").font(.plain(15))

                head("Pro")
                if store.pro { Line(title: "You have Pro") { Word("Manage", strong: true, line: true) { open(URL(string: "https://apps.apple.com/account/subscriptions")!) } } }
                Line(title: "Bought it before?") { Word("Restore", strong: true, line: true) { Task { await store.restore() } } }
                if let t = store.problem { Text(t).font(.plain(15)) }

                head("About")
                Word("Music credits", size: 18) { credits = true }
                Word("Terms of Use", size: 18) { open(URL(string: "https://projects.mamar.site/stepsync/terms.html")!) }
                Word("Privacy Policy", size: 18) { open(URL(string: "https://projects.mamar.site/stepsync/privacy.html")!) }
                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))").font(.plain(15)).padding(.top, 8)
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .onChange(of: p.save.settings.effects) { Director.shared.apply() }
        .onChange(of: p.save.settings.vibration) { Director.shared.apply() }
        .onChange(of: p.save.settings.calm) { Director.shared.apply() }
        .onDisappear { Director.shared.apply() }
    }
    private func head(_ title: String) -> some View { Text(title).font(.strong(21)).tracking(-0.4).padding(.top, 26).padding(.bottom, 2).accessibilityAddTraits(.isHeader) }
    private func ms(_ seconds: Double) -> String { "\(Int((seconds * 1000).rounded())) ms" }
    private func flip(_ on: Binding<Bool>) -> some View {
        Word(on.wrappedValue ? "On" : "Off", strong: true, size: 18) { on.wrappedValue.toggle() }.frame(minWidth: 60, alignment: .trailing)
    }
    private func pick<T: Hashable>(_ options: [(T, String)], _ now: T, _ set: @escaping (T) -> Void) -> some View {
        Menu { ForEach(options, id: \.0) { value, name in Button(name) { set(value) } } } label: {
            Text(options.first { $0.0 == now }?.1 ?? "").font(.strong(18)).lineLimit(1).frame(minHeight: 44)
        }
    }
}

/// Everyone whose music is in the game, with the licence of each song.
struct CreditsView: View {
    var back: (() -> Void)?
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let back { Word("Back", action: back).padding(.top, 16) }
                Text("Music credits").title(36).padding(.top, back == nil ? 30 : 4).accessibilityAddTraits(.isHeader)
                Text("Every song is by a musician who lets others use it. Songs are shortened and made equally loud.").padding(.top, 10).padding(.bottom, 8)
                ForEach(Library.shared.bundled.sorted { ($0.artist, $0.title) < ($1.artist, $1.title) }) { s in
                    VStack(alignment: .leading, spacing: 3) {
                        Rule().opacity(0.14).padding(.bottom, 9)
                        Text(s.title).font(.strong(17))
                        if let c = s.credit { Text(c).font(.plain(15)).textSelection(.enabled) }
                        HStack(spacing: 18) {
                            if let u = s.link.flatMap(URL.init(string:)) { Link("Source", destination: u) }
                            if let u = s.licence.flatMap(URL.init(string:)) { Link("Licence", destination: u) }
                        }
                        .font(.plain(15)).underline().frame(minHeight: 34)
                    }
                    .padding(.top, 8)
                }
                Text("Font: Familjen Grotesk by Familjen STHLM AB, SIL Open Font License 1.1.").font(.plain(15)).padding(.top, 20)
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }
}
