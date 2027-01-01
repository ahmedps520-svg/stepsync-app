import SwiftUI

struct RootView: View {
    @State private var d = Director.shared

    var body: some View {
        ZStack {
            SceneView().ignoresSafeArea()
            Group {
                switch d.screen {
                case .welcome: WelcomeView()
                case .home: HomeView()
                case .tour: TourView()
                case .songs: SongsView()
                case .mine: MineView()
                case .locker: LockerView()
                case .play: if let game = d.game { PlayView(game: game).id(ObjectIdentifier(game)) }
                case .results: if let o = d.outcome, let g = d.gain { ResultsView(o: o, gain: g) }
                }
            }
            .transition(.opacity)
            if let plan = d.chosen {
                Color.ink.opacity(0.3).ignoresSafeArea().onTapGesture { d.chosen = nil }.accessibilityLabel("Close").accessibilityAddTraits(.isButton).transition(.opacity).zIndex(1)
                // For VoiceOver only the card is there until it is closed.
                SongCard(plan: plan).accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape) { d.chosen = nil }.frame(maxHeight: .infinity, alignment: .bottom).transition(.move(edge: .bottom)).zIndex(2)
            }
        }
        .font(.plain(17)).foregroundStyle(Color.ink).tint(.ink)
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { d.show.inset = [Float($0.top), Float($0.bottom)] }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(.easeOut(duration: 0.24), value: d.chosen == nil)
        .sheet(item: $d.sheet) { s in
            Group {
                switch s {
                case .settings: SettingsView()
                case .pro: ProView()
                case .credits: CreditsView()
                case .missions: MissionsView()
                }
            }
            .font(.plain(17)).foregroundStyle(Color.ink).tint(.ink).dynamicTypeSize(...DynamicTypeSize.xLarge)
            .presentationBackground(d.world.look.sheet).presentationCornerRadius(12).preferredColorScheme(.light)
        }
    }
}
