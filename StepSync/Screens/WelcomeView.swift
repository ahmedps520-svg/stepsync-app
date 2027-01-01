import SwiftUI

struct WelcomeView: View {
    @State private var page = 0
    @State private var d = Director.shared
    private let p = Profile.shared
    var body: some View {
        let look = d.world.look
        VStack(alignment: .leading, spacing: 0) {
            Text("Step Sync").font(.strong(21)).tracking(-0.4).frame(height: 48).padding(.top, 8).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 90)
            VStack(alignment: .leading, spacing: 12) {
                switch page {
                case 0:
                    Text("Your feet play the music").title(42)
                    Text("Hold your iPhone above your feet and step to the beat. The camera sees every lift, stomp and slide.").padding(.bottom, 10)
                    MainButton("How it works") { next() }
                case 1:
                    Text("Step when a tile lands in its frame").title(32)
                    Text("**\(Text("Left foot").foregroundStyle(look.words(.left)))** and **\(Text("right foot").foregroundStyle(look.words(.right)))** have their own side.")
                    Text("**Long tiles:** keep that foot down until the tile is gone.")
                    Text("**Joined tiles:** both feet at once.")
                    Text("**Freeze:** stand still. **Shuffle:** step as fast as you can.").padding(.bottom, 10)
                    MainButton("Next") { next() }
                default:
                    Text("How do you want to play?").title(36)
                    Text("The camera picture stays on your iPhone. It is never recorded, saved or sent.").padding(.bottom, 10)
                    MainButton("With my feet") { choose(.feet) }
                    MainButton("With my fingers", filled: false) { choose(.fingers) }
                    Text("By playing you accept the [Terms](https://projects.mamar.site/stepsync/terms.html) and the [Privacy Policy](https://projects.mamar.site/stepsync/privacy.html).").font(.plain(14))
                }
            }
            .begins(.home)
        }
        .padding(.horizontal, 24).padding(.bottom, 14)
        .onAppear { d.playTune() }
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
