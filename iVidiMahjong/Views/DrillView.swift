import StoreKit
import SwiftUI

enum DrillSession: Hashable {
    case practice(DrillKind)
    case review
    case daily
}

/// Runs questions one after the other: endless practice of one kind, the questions missed
/// before, or the five of the day.
struct DrillView: View {
    @EnvironmentObject var loc: Localization
    @Environment(\.requestReview) private var requestReview
    @ObservedObject var progress: AcademyProgress
    let session: DrillSession
    let onBack: () -> Void

    private struct Item {
        let ref: DrillRef
        let question: DrillQuestion
        init(_ ref: DrillRef) { self.ref = ref; question = makeQuestion(ref) }
    }

    @AppStorage("ividimahjong-wait-level") private var waitLevel = 0
    @AppStorage("ividimahjong-score-level") private var scoreLevel = 0
    /// Fixed when the screen opens, so a challenge that runs past midnight stays one challenge.
    @State private var day = DailyChallenge.day()
    @State private var item: Item?
    @State private var number = 0
    @State private var answered = false

    private var pt: Bool { loc.lang == .pt }

    var body: some View {
        ZStack {
            BackgroundGlow()
            VStack(spacing: 0) {
                ScreenHeader(title: title, onBack: onBack)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let item {
                            Text(status(item.ref.kind)).rounded(12, .semibold).foregroundColor(Theme.accent)
                            if case .practice(let kind) = session, kind.hasLevels { levelPicker(kind) }
                            QuestionView(question: item.question, onAnswer: { record(item.ref, $0) })
                                .id(number)
                            if answered {
                                Button(nextLabel, action: next).buttonStyle(PrimaryButtonStyle())
                                    .frame(maxWidth: .infinity)
                                    .accessibilityIdentifier("next-question")
                            }
                        } else if session == .daily {
                            dailySummary
                        } else if session == .review {
                            reviewDone
                        }
                    }
                    .frame(maxWidth: 680).padding(20).frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear { if item == nil { next() } }
    }

    private var title: String {
        switch session {
        case .practice(let kind): return drillTitle(kind, loc.lang)
        case .review: return pt ? "Rever erros" : "Review mistakes"
        case .daily: return pt ? "Desafio do dia" : "Daily challenge"
        }
    }

    private func status(_ kind: DrillKind) -> String {
        switch session {
        case .practice:
            let stats = progress.stats(kind)
            return pt ? "Série atual \(stats.streak) · melhor \(stats.bestStreak) · acertos \(stats.correct)/\(stats.answered)"
                      : "Streak \(stats.streak) · best \(stats.bestStreak) · correct \(stats.correct)/\(stats.answered)"
        case .review:
            return "\(drillTitle(kind, loc.lang)) · " + (pt ? "por rever: \(progress.review.count)" : "to review: \(progress.review.count)")
        case .daily:
            let done = progress.dailyResults(day).count
            return "\(drillTitle(kind, loc.lang)) · \(answered ? done : done + 1)/\(DailyChallenge.questions(for: day).count)"
        }
    }

    private var nextLabel: String {
        if session == .daily && progress.dailyResults(day).count == DailyChallenge.questions(for: day).count {
            return pt ? "Ver resultado" : "See result"
        }
        return pt ? "Próxima" : "Next"
    }

    private func levelPicker(_ kind: DrillKind) -> some View {
        Picker("", selection: Binding(
            get: { kind == .waits ? waitLevel : scoreLevel },
            set: { if kind == .waits { waitLevel = $0 } else { scoreLevel = $0 }; next() }
        )) {
            Text(kind == .waits ? (pt ? "Básico" : "Basic") : (pt ? "Mão fechada" : "Closed hand")).tag(0)
            Text(kind == .waits ? (pt ? "Um só naipe" : "One suit") : (pt ? "Mão aberta" : "Open hand")).tag(1)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private func next() {
        let ref: DrillRef?
        switch session {
        case .practice(let kind): ref = .random(kind, level: kind == .waits ? waitLevel : scoreLevel)
        case .review: ref = progress.review.first
        case .daily: ref = DailyChallenge.questions(for: day).dropFirst(progress.dailyResults(day).count).first
        }
        item = ref.map(Item.init)
        number += 1
        answered = false
    }

    private func record(_ ref: DrillRef, _ right: Bool) {
        switch session {
        case .practice: progress.record(ref, correct: right)
        case .review: progress.recordReview(ref, correct: right)
        case .daily: progress.recordDaily(ref, correct: right, day: day)
        }
        answered = true
    }

    // MARK: - Endings

    private var dailySummary: some View {
        let results = progress.dailyResults(day)
        let streak = progress.dailyStreak(day)
        return AcademyCard {
            Text(pt ? "\(results.filter { $0 }.count) de \(results.count) certas" : "\(results.filter { $0 }.count) of \(results.count) correct")
                .rounded(26, .bold).foregroundColor(Theme.text)
                .accessibilityIdentifier("daily-result")
            HStack(spacing: 8) {
                ForEach(Array(results.enumerated()), id: \.offset) { _, right in
                    Image(systemName: right ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.title2).foregroundColor(right ? Theme.ok : Theme.danger)
                }
            }
            .accessibilityHidden(true)
            Label(pt ? (streak == 1 ? "1 dia seguido" : "\(streak) dias seguidos") : (streak == 1 ? "1 day in a row" : "\(streak) days in a row"), systemImage: "flame.fill")
                .rounded(15, .semibold).foregroundColor(Theme.accent)
            Text(pt ? "Amanhã há cinco perguntas novas. As que falhaste ficam em \"Rever erros\"."
                    : "Five new questions tomorrow. The ones you missed are in \"Review mistakes\".")
                .rounded(14).foregroundColor(Theme.textDim).fixedSize(horizontal: false, vertical: true)
            Button(pt ? "Voltar à Academia" : "Back to the Academy", action: onBack).buttonStyle(PrimaryButtonStyle())
        }
        .onAppear { if streak >= 3, RatingPrompt.shouldAsk() { requestReview() } }
    }

    private var reviewDone: some View {
        AcademyCard {
            Text(pt ? "Tudo revisto" : "All reviewed").rounded(26, .bold).foregroundColor(Theme.text)
            Text(pt ? "Não tens perguntas por rever. As que falhares nos treinos aparecem aqui."
                    : "Nothing left to review. Questions you miss in the drills show up here.")
                .rounded(14).foregroundColor(Theme.textDim).fixedSize(horizontal: false, vertical: true)
            Button(pt ? "Voltar à Academia" : "Back to the Academy", action: onBack).buttonStyle(PrimaryButtonStyle())
        }
    }
}

/// Asks for a rating at most once per app version, and only after something went well.
enum RatingPrompt {
    static func shouldAsk(defaults: UserDefaults = .standard) -> Bool {
        let key = "ividimahjong-rating-asked"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        guard defaults.string(forKey: key) != version else { return false }
        defaults.set(version, forKey: key)
        return true
    }
}
