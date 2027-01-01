import SwiftUI

struct WelcomeView: View {
    @State private var page = 0
    @State private var d = Director.shared
    private let p = Profile.shared
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: -8) {
                Text("STEP").foregroundStyle(.white)
                Text("SYNC").foregroundStyle(.sync)
            }
            .font(.wide(66)).tracking(-2).glow(Color(red: 0.55, green: 0.3, blue: 1), 26).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 20).padding(.top, 50)
            Spacer()
            VStack(spacing: 16) {
                switch page {
                case 0:
                    Text("Your feet are the controller").font(.wide(24)).multilineTextAlignment(.center)
                    Text("Hold your iPhone over your feet and step to real music. The camera sees every lift, stomp and slide.").multilineTextAlignment(.center)
                    BigButton(title: "SHOW ME") { next() }
                case 1:
                    Text("Three kinds of tiles").font(.wide(24)).multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 13) {
                        rule("square.fill", .leftFoot, "Step", "when the tile reaches its frame")
                        rule("rectangle.portrait.fill", .rightFoot, "Hold", "on long tiles until they end")
                        rule("square.split.2x1.fill", .gold, "Jump", "with both feet when two are linked")
                        rule("snowflake", .leftFoot, "Freeze", "means stand completely still")
                        rule("bolt.fill", .gold, "Shuffle", "means step as fast as you can")
                    }
                    BigButton(title: "GOT IT") { next() }
                default:
                    Text("How do you want to play?").font(.wide(24)).multilineTextAlignment(.center)
                    Text("The camera picture is checked on your iPhone only. It is never recorded, saved or sent.").font(.subheadline).multilineTextAlignment(.center)
                    BigButton(title: "WITH MY FEET", symbol: "shoe.2.fill") { choose(.feet) }
                    BigButton(title: "WITH MY FINGERS", symbol: "hand.tap.fill", style: AnyShapeStyle(.white.opacity(0.16))) { choose(.fingers) }
                    Text("By playing you accept the [Terms](https://projects.mamar.site/stepsync/terms.html) and the [Privacy Policy](https://projects.mamar.site/stepsync/privacy.html).").font(.caption).foregroundStyle(.white.opacity(0.7)).tint(.white).multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(.white).padding(24).panel(36, strength: 0.62).padding(.horizontal, 10).padding(.bottom, 8)
        }
        .onAppear { d.playTune() }
    }
    private func rule(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).font(.title3.weight(.black)).foregroundStyle(color).frame(width: 30)
            Text("**\(title)** \(text)").font(.subheadline)
        }
    }
    private func next() {
        Player.shared.effect(.tap)
        Haptics.select()
        withAnimation(.snappy) { page += 1 }
    }
    private func choose(_ i: Save.Settings.Input) {
        p.save.settings.input = i
        Player.shared.effect(.go)
        d.welcomeDone()
    }
}
