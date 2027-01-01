import SwiftUI

struct RootView: View {
    @State private var d = Director.shared

    var body: some View {
        ZStack {
            SceneView().ignoresSafeArea()
            if d.screen != .play, d.screen != .home, d.screen != .welcome, d.screen != .locker {
                LinearGradient(colors: [.ink.opacity(0.72), .ink.opacity(0.35), .ink.opacity(0.72)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().transition(.opacity)
            }
            switch d.screen {
            case .welcome: WelcomeView().transition(.opacity)
            case .home: HomeView().transition(.opacity.combined(with: .scale(scale: 1.04)))
            case .tour: TourView().transition(.opacity.combined(with: .offset(y: 30)))
            case .songs: SongsView().transition(.opacity.combined(with: .offset(y: 30)))
            case .mine: MineView().transition(.opacity.combined(with: .offset(y: 30)))
            case .locker: LockerView().transition(.opacity)
            case .play: if let game = d.game { PlayView(game: game).id(ObjectIdentifier(game)).transition(.opacity) }
            case .results: if let o = d.outcome, let g = d.gain { ResultsView(o: o, gain: g).transition(.opacity) }
            }
            if let plan = d.chosen {
                SongCard(plan: plan).zIndex(2).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(.spring(duration: 0.4, bounce: 0.18), value: d.chosen == nil)
        .sheet(item: $d.sheet) { s in
            Group {
                switch s {
                case .settings: SettingsView()
                case .pro: ProView()
                case .credits: CreditsView()
                case .missions: MissionsView()
                }
            }
            .presentationDragIndicator(.visible).presentationCornerRadius(34).preferredColorScheme(.dark)
        }
    }
}
