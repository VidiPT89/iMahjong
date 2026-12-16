import SwiftUI

enum AppScreen {
    case menu, howToPlay, game, levelSelect
    case traditionalSetup, traditionalTable
    case academy, lesson(Int), drill(DrillSession)
}

final class DifficultyStore: ObservableObject {
    @Published var value: Difficulty {
        didSet { UserDefaults.standard.set(value.rawValue, forKey: "ividimahjong-difficulty") }
    }

    init() {
        if let stored = UserDefaults.standard.string(forKey: "ividimahjong-difficulty"), let d = Difficulty(rawValue: stored) {
            value = d
        } else {
            value = .easy
        }
    }
}

struct RootView: View {
    @StateObject private var loc = Localization.shared
    @StateObject private var engine = GameEngine()
    @StateObject private var difficultyStore = DifficultyStore()
    @State private var screen: AppScreen = .menu
    @State private var hasSave = SaveStore.hasSave()
    @State private var humanSeats: [Bool] = [true, false, false, false]
    @State private var localMatch: LocalMatch?
    @State private var hasMatch = MatchStore.standard.load() != nil
    @AppStorage("ividimahjong-bot-level") private var botLevel: BotLevel = .normal
    @StateObject private var progress = AcademyProgress()

    var body: some View {
        ZStack {
            switch screen {
            case .menu:
                MainMenuView(
                    hasSave: hasSave,
                    selectedDifficulty: $difficultyStore.value,
                    onPlay: { startNewGame() },
                    onContinue: { continueGame() },
                    onLevels: { withAnimation(Theme.ease) { screen = .levelSelect } },
                    onHowToPlay: { withAnimation(Theme.ease) { screen = .howToPlay } },
                    onTraditionalMode: { withAnimation(Theme.ease) { screen = .traditionalSetup } },
                    onAcademy: { withAnimation(Theme.ease) { screen = .academy } },
                    lessonsDone: progress.completedLessons.count,
                    hasMatch: hasMatch,
                    dailyDone: progress.dailyResults(DailyChallenge.day()).count == DailyChallenge.questions(for: DailyChallenge.day()).count,
                    onContinueMatch: { continueMatch() },
                    onDaily: { withAnimation(Theme.ease) { screen = .drill(.daily) } }
                )
            case .academy:
                AcademyView(
                    progress: progress,
                    onBack: { withAnimation(Theme.ease) { screen = .menu } },
                    onLesson: { i in withAnimation(Theme.ease) { screen = .lesson(i) } },
                    onDrill: { session in withAnimation(Theme.ease) { screen = .drill(session) } },
                    onTable: { withAnimation(Theme.ease) { screen = .traditionalSetup } }
                )
            case .lesson(let index):
                LessonView(
                    progress: progress, index: index,
                    onBack: { withAnimation(Theme.ease) { screen = .academy } },
                    onNext: { i in withAnimation(Theme.ease) { screen = .lesson(i) } }
                )
                .id(index)
            case .drill(let session):
                DrillView(progress: progress, session: session, onBack: { withAnimation(Theme.ease) { screen = .academy } })
                    .id(session)
            case .howToPlay:
                HowToPlayView(onClose: { withAnimation(Theme.ease) { screen = .menu } })
            case .levelSelect:
                LevelSelectView(
                    onBack: { withAnimation(Theme.ease) { screen = .menu } },
                    onSelectLevel: { level in startLevel(level) }
                )
            case .game:
                GameView(engine: engine, onExit: {
                    hasSave = SaveStore.hasSave()
                    withAnimation(Theme.ease) { screen = .menu }
                })
            case .traditionalSetup:
                TraditionalSetupView(
                    humanSeats: $humanSeats,
                    botLevel: $botLevel,
                    hasMatch: hasMatch,
                    onBack: { withAnimation(Theme.ease) { screen = .menu } },
                    onContinue: { continueMatch() },
                    onStart: {
                        let match = LocalMatch(isHuman: humanSeats, botLevel: botLevel, store: .standard)
                        localMatch = match
                        match.startHand()
                        withAnimation(Theme.ease) { screen = .traditionalTable }
                    }
                )
            case .traditionalTable:
                if let localMatch {
                    TraditionalTableView(match: localMatch, onExit: {
                        localMatch.stop()
                        self.localMatch = nil
                        hasMatch = MatchStore.standard.load() != nil
                        withAnimation(Theme.ease) { screen = .traditionalSetup }
                    })
                }
            }
        }
        .environmentObject(loc)
        .transition(.opacity)
        #if DEBUG
        .onAppear(perform: openDebugScreen)
        #endif
    }

    #if DEBUG
    /// Debug builds only: `-ividimahjong-debug-screen <solitaire|levels|level1|riichi|coach|howto|academy|lesson3|waits|discard|path|yaku|safety|score|daily|setup|saved-call|result|actions>`
    /// opens that screen directly, so store screenshots can be captured on the Mac without
    /// UI automation. Riichi runs with four bots so the table fills up on its own.
    private func openDebugScreen() {
        let debugScreen = UserDefaults.standard.string(forKey: "ividimahjong-debug-screen")
        switch debugScreen {
        case "solitaire": startNewGame()
        case "levels": screen = .levelSelect
        case "level1": startLevel(1)
        case "howto": screen = .howToPlay
        case "academy": screen = .academy
        case "lesson3": screen = .lesson(2)
        case "waits": screen = .drill(.practice(.waits))
        case "discard": screen = .drill(.practice(.discard))
        case "score": screen = .drill(.practice(.score))
        case "path": screen = .drill(.practice(.path))
        case "yaku": screen = .drill(.practice(.yaku))
        case "safety": screen = .drill(.practice(.safety))
        case "daily": screen = .drill(.daily)
        case "setup": screen = .traditionalSetup
        case "riichi", "coach":
            let match = LocalMatch(isHuman: [debugScreen == "coach", false, false, false])
            localMatch = match
            match.startHand()
            screen = .traditionalTable
        case "result": showLastHandResult()
        case "actions": showTableActions()
        case "saved-call":
            savePendingCall()
            hasMatch = true
        default: break
        }
    }

    /// A drawn hand that can win, declare Riichi or call a concealed Kan.
    private func showTableActions() {
        let match = LocalMatch(isHuman: [true, false, false, false])
        localMatch = match
        match.startHand()
        match.engine.seats[0].hand = ["m1", "m1", "m1", "m1", "m2", "m3", "p2", "p3", "p4", "s6", "s7", "s8", "dR", "dR"]
        match.engine.turnDrawnTile = "dR"
        screen = .traditionalTable
    }

    /// Wins the last hand of a match with a repeat and a riichi stick on the table.
    private func showLastHandResult() {
        let match = LocalMatch(restoring: MatchSnapshot(
            isHuman: [true, false, false, false], botLevel: .normal, points: [23000, 27000, 26000, 23000],
            riichiSticksOnTable: 1, honba: 1, roundWind: "wE", handNumber: 4, dealerSeat: 3, hand: nil
        ))
        localMatch = match
        match.startHand()
        match.stop()
        let game = match.engine!
        game.seats[0].hand = ["m2", "m3", "m4", "p2", "p3", "p4", "p6", "p7", "p8", "s2", "s3", "s4", "s5", "s5"]
        game.seats[0].discardHistory = ["wN"]
        game.currentSeat = 0
        game.turnDrawnTile = "s4"
        game.phase = .discard
        match.humanDeclareTsumo()
        screen = .traditionalTable
    }

    /// Plays a hand until the player at East can claim a discard, and saves the match there.
    private func savePendingCall() {
        while true {
            let game = RiichiEngine()
            while game.phase != .ended {
                switch game.phase {
                case .draw: _ = game.draw()
                case .discard: game.discard(game.turnDrawnTile ?? game.legalDiscards()[0])
                default:
                    if let mine = game.getReactionSummary()[0], mine.pon || !mine.chi.isEmpty, !mine.ron {
                        return MatchStore.standard.save(MatchSnapshot(
                            isHuman: [true, false, false, false], botLevel: .normal, points: game.seats.map(\.points),
                            riichiSticksOnTable: 0, honba: 0, roundWind: "wE", handNumber: 1, dealerSeat: 0, hand: EngineSnapshot(game)
                        ))
                    }
                    _ = game.resolveReactions([:])
                }
            }
        }
    }
    #endif

    private func startNewGame() {
        engine.reset(difficulty: difficultyStore.value)
        SaveStore.clear()
        hasSave = false
        withAnimation(Theme.ease) { screen = .game }
    }

    private func startLevel(_ level: Int) {
        engine.startLevel(level)
        SaveStore.clear()
        hasSave = false
        withAnimation(Theme.ease) { screen = .game }
    }

    private func continueMatch() {
        guard let save = MatchStore.standard.load() else {
            hasMatch = false
            return
        }
        let match = LocalMatch(restoring: save, store: .standard)
        localMatch = match
        match.resume()
        withAnimation(Theme.ease) { screen = .traditionalTable }
    }

    private func continueGame() {
        if let snapshot = SaveStore.load() {
            engine.restore(from: snapshot)
        } else {
            engine.reset(difficulty: difficultyStore.value)
        }
        withAnimation(Theme.ease) { screen = .game }
    }
}
