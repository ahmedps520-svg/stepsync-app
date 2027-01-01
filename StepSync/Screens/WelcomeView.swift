import SwiftUI

struct WelcomeView: View {
    @State private var page = 0
    @State private var d = Director.shared
    private let p = Profile.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Logo(size: 40).padding(.top, 14)
            Spacer(minLength: 60)
            VStack(alignment: .leading, spacing: 16) {
                switch page {
                case 0:
                    head("Step to the beat")
                    Text("Hold your iPhone above your feet and dance down the street. The camera sees every lift, stomp and slide.").padding(.bottom, 8)
                    MainButton("How it works") { next() }
                case 1:
                    head("Hit the tiles")
                    rule(Color(hex: 0xf0243f), "Red tiles are for your left foot, cyan ones for the right. Step when a tile lands in its frame.", .foot(.right))
                    rule(Color(hex: 0xf0243f), "Long tile: keep that foot down until it is gone.")
                    rule(.gold, "Joined tiles: both feet at once.")
                    rule(Color(hex: 0xbdeaff), "Ice: freeze. Gold road: step as fast as you can.")
                    rule(Color(hex: 0x54d97a), "Mistakes empty the bar with the heart. When it is empty, the song is lost.").padding(.bottom, 8)
                    MainButton("Next") { next() }
                default:
                    head("How will you play?")
                    Text("The camera picture stays on your iPhone. It is never recorded, saved or sent.").padding(.bottom, 8)
                    MainButton("With my feet") { choose(.feet) }
                    MainButton("With my fingers", .violet) { choose(.fingers) }
                    Text("By playing you accept the [Terms](https://projects.mamar.site/stepsync/terms.html) and the [Privacy Policy](https://projects.mamar.site/stepsync/privacy.html).").font(.text(17)).foregroundStyle(Color.soft).tint(.gold)
                }
            }
            .font(.text(23)).padding(.top, 50).based().begins(.home)
        }
        .padding(.horizontal, 24).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { d.playTune() }
    }
    private func head(_ text: String) -> some View { Text(text).font(.big(21)).foregroundStyle(Color.gold).lineLimit(1).minimumScaleFactor(0.6).outlined().accessibilityAddTraits(.isHeader) }
    private func rule(_ color: Color, _ text: String, _ second: Color? = nil) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 8) { ForEach([color, second].compactMap { $0 }, id: \.self) { $0.frame(width: 22, height: 14).framed(.edge, 2) } }.padding(.top, 7)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func next() {
        Player.shared.effect(.tap)
        Haptics.select()
        withAnimation(.easeOut(duration: 0.2)) { page += 1 }
    }
    private func choose(_ i: Save.Settings.Input) {
        p.save.settings.input = i
        Player.shared.effect(.go)
        d.welcomeDone()
    }
}
