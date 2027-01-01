import SwiftUI

struct SettingsView: View {
    @State private var p = Profile.shared
    @State private var store = Store.shared
    @State private var credits = false
    @Environment(\.openURL) private var open

    var body: some View {
        NavigationStack {
            Form {
                Section("Game") {
                    Picker("Play with", selection: $p.save.settings.input) {
                        Text("My feet").tag(Save.Settings.Input.feet)
                        Text("My fingers").tag(Save.Settings.Input.fingers)
                    }
                    VStack(alignment: .leading) {
                        Text("Sound effects")
                        Slider(value: $p.save.settings.effects, in: 0...1).accessibilityLabel("Sound effects")
                    }
                    Toggle("Vibration", isOn: $p.save.settings.vibration)
                    Toggle("Calmer picture", isOn: $p.save.settings.calm)
                }
                Section {
                    Picker("Camera", selection: $p.save.settings.side) {
                        Text("Rear, above my feet").tag(FeetCamera.Side.rear)
                        Text("Front, phone on the floor").tag(FeetCamera.Side.front)
                    }
                    Toggle("Wide view (0.5×)", isOn: $p.save.settings.wide)
                    Picker("Sensitivity", selection: $p.save.settings.sensitivity) {
                        Text("Calm").tag(Motion.Sensitivity.low)
                        Text("Normal").tag(Motion.Sensitivity.normal)
                        Text("Sensitive").tag(Motion.Sensitivity.high)
                    }
                    LabeledContent("Learned camera delay", value: "\(Int((p.save.settings.cameraOffset * 1000).rounded())) ms")
                    Button("Learn it again") { p.save.settings.cameraOffset = 0 }
                } header: { Text("Feet") } footer: { Text("Step Sync learns from your steps how much later the camera sees them than you hear the music.") }
                Section {
                    Stepper(value: $p.save.settings.fingerOffset, in: -0.15...0.15, step: 0.01) { LabeledContent("Shift", value: "\(Int((p.save.settings.fingerOffset * 1000).rounded())) ms") }
                } header: { Text("Fingers") } footer: { Text("Raise this if your taps are judged late although they feel right, for example with wireless headphones.") }
                Section("Step Sync Pro") {
                    if store.pro { Label("Pro is active", systemImage: "crown.fill").foregroundStyle(Color.gold) }
                    Button("Restore purchases") { Task { await store.restore() } }
                    if store.pro { Button("Manage subscription") { open(URL(string: "https://apps.apple.com/account/subscriptions")!) } }
                    if let t = store.problem { Text(t).font(.footnote).foregroundStyle(.secondary) }
                }
                Section("About") {
                    Button("Music credits") { credits = true }
                    Link("Terms of Use", destination: URL(string: "https://projects.mamar.site/stepsync/terms.html")!)
                    Link("Privacy Policy", destination: URL(string: "https://projects.mamar.site/stepsync/privacy.html")!)
                    LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $credits) { CreditsView() }
        }
        .tint(.leftFoot)
        .onChange(of: p.save.settings.effects) { Director.shared.apply() }
        .onChange(of: p.save.settings.vibration) { Director.shared.apply() }
        .onChange(of: p.save.settings.calm) { Director.shared.apply() }
        .onDisappear { Director.shared.apply() }
    }
}

/// Everyone whose music is in the game, with the licence of each song.
struct CreditsView: View {
    var body: some View {
        List {
            Section { Text("The music in Step Sync is made by real musicians who share their work. Thank you!") }
            ForEach(Dictionary(grouping: Library.shared.bundled, by: \.artist).sorted { $0.key < $1.key }, id: \.key) { artist, songs in
                Section(artist) {
                    ForEach(songs) { s in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.title).font(.headline)
                            if let c = s.credit { Text(c).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                            if let l = s.link, let u = URL(string: l) { Link("Source", destination: u).font(.caption) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Music")
    }
}
