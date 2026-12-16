import Foundation

/// Lesson completion, drill accuracy, questions to review and the daily streak. Kept on
/// this device only.
final class AcademyProgress: ObservableObject {
    struct DrillStats: Codable, Equatable {
        var answered = 0
        var correct = 0
        var streak = 0
        var bestStreak = 0
    }

    struct Daily: Codable, Equatable {
        /// The day `results` belongs to, and one entry per question already answered.
        var day = ""
        var results: [Bool] = []
        var lastFinished: String?
        var streak = 0
        var bestStreak = 0
    }

    static let reviewLimit = 30

    private let defaults: UserDefaults
    private let lessonsKey = "ividimahjong-academy-lessons"
    private let reviewKey = "ividimahjong-academy-review"
    private let dailyKey = "ividimahjong-academy-daily"
    private func statsKey(_ kind: DrillKind) -> String { "ividimahjong-academy-drill-\(kind.rawValue)" }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        objectWillChange.send()
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    // MARK: - Lessons

    var completedLessons: Set<String> {
        Set(defaults.stringArray(forKey: lessonsKey) ?? [])
    }

    func markLessonDone(_ id: String) {
        objectWillChange.send()
        defaults.set(Array(completedLessons.union([id])).sorted(), forKey: lessonsKey)
    }

    // MARK: - Drills

    func stats(_ kind: DrillKind) -> DrillStats { read(DrillStats.self, statsKey(kind)) ?? DrillStats() }

    /// Counts an answer and keeps missed questions for later review.
    func record(_ ref: DrillRef, correct: Bool) {
        record(ref.kind, correct: correct)
        if !correct { write(Array((review.filter { $0 != ref } + [ref]).suffix(Self.reviewLimit)), reviewKey) }
    }

    func record(_ kind: DrillKind, correct: Bool) {
        var s = stats(kind)
        s.answered += 1
        if correct {
            s.correct += 1
            s.streak += 1
            s.bestStreak = max(s.bestStreak, s.streak)
        } else {
            s.streak = 0
        }
        write(s, statsKey(kind))
    }

    /// Missed questions, oldest first.
    var review: [DrillRef] { read([DrillRef].self, reviewKey) ?? [] }

    /// A reviewed question leaves the list once it is right; otherwise it goes to the end.
    func recordReview(_ ref: DrillRef, correct: Bool) {
        write(review.filter { $0 != ref } + (correct ? [] : [ref]), reviewKey)
    }

    // MARK: - Challenge of the day

    private var daily: Daily { read(Daily.self, dailyKey) ?? Daily() }

    /// Flying west can bring back a date whose next day is already finished; that earlier
    /// day then stays closed and the streak stands.
    private func alreadyAhead(_ day: String) -> Bool {
        daily.lastFinished.map { DailyChallenge.dayBefore($0) == day } ?? false
    }

    func dailyResults(_ day: String) -> [Bool] { daily.day == day || alreadyAhead(day) ? daily.results : [] }

    /// Days in a row with the challenge finished; still alive today if yesterday counted.
    func dailyStreak(_ day: String) -> Int {
        let d = daily
        guard let last = d.lastFinished, last == day || alreadyAhead(day) || last == DailyChallenge.dayBefore(day) else { return 0 }
        return d.streak
    }

    func recordDaily(_ ref: DrillRef, correct: Bool, day: String) {
        guard !alreadyAhead(day) else { return }
        record(ref, correct: correct)
        let total = DailyChallenge.questions(for: day).count
        var d = daily
        if d.day != day { d.day = day; d.results = [] }
        guard d.results.count < total else { return }
        d.results.append(correct)
        if d.results.count == total, d.lastFinished != day {
            d.streak = dailyStreak(day) + 1
            d.bestStreak = max(d.bestStreak, d.streak)
            d.lastFinished = day
        }
        write(d, dailyKey)
    }
}
