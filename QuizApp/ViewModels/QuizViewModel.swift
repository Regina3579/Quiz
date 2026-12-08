//
//  QuizViewModel.swift
//  QuizApp
//
//  Drives one play-through of a single level (about ten questions).
//  No timer — kids answer at their own pace so it stays fun and educational.
//

import SwiftUI

@MainActor
final class QuizViewModel: ObservableObject {

    let island: Island
    let level: Level

    @Published private(set) var currentIndex = 0
    @Published private(set) var score = 0
    @Published private(set) var selectedOption: Int?
    @Published private(set) var hasAnswered = false
    @Published private(set) var isFinished = false

    /// Answers struck out by a hint on the question showing now. Cleared on
    /// every move to the next question, so a hint is bought per question and
    /// never carries over.
    @Published private(set) var eliminated: Set<Int> = []

    /// Per-question record of correctness, used for the recap row.
    @Published private(set) var results: [Bool] = []

    /// The answer tapped on each question so far, in step with `results`.
    /// Kept so the result screen can go back over the ones that went wrong
    /// and show what was picked next to what was right.
    @Published private(set) var picks: [Int?] = []

    /// The questions this round got wrong, for "Review Wrong Answers".
    var mistakes: [Mistake] {
        Mistake.list(questions: questions, results: results, picks: picks)
    }

    init(island: Island, level: Level) {
        self.island = island
        self.level = level
        // Pick up where the child left off, if this level was half played.
        if let saved = QuizResume.load(islandID: island.id, level: level.number) {
            restore(saved)
        }
    }

    // MARK: - Derived state

    var questions: [Question] { level.questions }
    var currentQuestion: Question { questions[currentIndex] }
    var totalQuestions: Int { questions.count }
    var isLastQuestion: Bool { currentIndex == totalQuestions - 1 }

    var progress: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(currentIndex) / Double(totalQuestions)
    }

    var scorePercent: Int {
        guard totalQuestions > 0 else { return 0 }
        return Int((Double(score) / Double(totalQuestions) * 100).rounded())
    }

    /// Stars earned for this attempt, 0…3.
    var starsEarned: Int {
        switch scorePercent {
        case 90...: return 3
        case 70...: return 2
        case 50...: return 1
        default: return 0
        }
    }

    // MARK: - Actions

    func select(_ index: Int) {
        guard !hasAnswered else { return }
        selectedOption = index
        hasAnswered = true

        let correct = currentQuestion.isCorrect(index)
        if correct { score += 1 }
        results.append(correct)
        picks.append(index)

        // Cheery sound + vibration for correct, buzzer + vibration for wrong.
        if correct { Sound.correct() } else { Sound.wrong() }
        persist()
    }

    /// How many hints have been bought for the question showing now, the
    /// written clue included. This is what the price ladder counts.
    var hintsUsed: Int { hintsTaken }

    /// How many hints this question can give up.
    ///
    /// Always two fewer than the number of answers, so the last hint leaves a
    /// choice rather than handing the answer over. Four answers means two
    /// hints; a question with only two answers offers none.
    var hintsPossible: Int { max(0, currentQuestion.options.count - 2) }

    /// The written clue showing now, once Hint 1 has been bought for a
    /// question that has one. Cleared with everything else on the next
    /// question.
    @Published private(set) var clue: String?

    /// Whether this question has a written clue waiting behind Hint 1.
    var hasClue: Bool { HintBook.hasClue(for: currentQuestion.prompt) }

    /// Hints already taken, counting the clue as one of them.
    var hintsTaken: Int { eliminated.count + (clue == nil ? 0 : 1) }

    /// How many hints this question will sell, never more than two.
    ///
    /// The cap matters. Without it, adding a written clue quietly gave a
    /// question a third hint — clue, cross out, cross out — priced 10, 20 and
    /// 20, because the ladder only has two rungs and repeats the last. Two
    /// hints were asked for and two is what there are: a clue then a crossing
    /// out where a clue exists, two crossings out where one does not.
    var hintsForSale: Int {
        min(GemRules.hintCosts.count, hintsPossible + (hasClue ? 1 : 0))
    }

    /// Whether another hint can still be bought.
    var canBuyHint: Bool { !hasAnswered && hintsTaken < hintsForSale }

    /// Strikes out one more wrong answer.
    ///
    /// The right answer is filtered out before anything is picked, so no
    /// shuffle can ever strike it. Call only after the gems have been taken.
    /// Gives the next hint: the written clue first when there is one, then a
    /// crossed-out answer. The clue comes first deliberately — it nudges
    /// without narrowing, which is what a first hint should do.
    func revealHint() {
        guard canBuyHint else { return }
        if hasClue, clue == nil {
            clue = HintBook.clue(for: currentQuestion.prompt)
        } else {
            let wrong = currentQuestion.options.indices
                .filter { $0 != currentQuestion.correctIndex && !eliminated.contains($0) }
            if let struck = wrong.randomElement() { eliminated.insert(struck) }
        }
        // Saved straight away: the gems are already spent, so a child who
        // leaves and comes back must find the hint still there, not pay twice.
        persist()
    }

    /// Whether 50-50 Magic is worth offering.
    ///
    /// Only on an untouched question. Once a hint has been bought there is
    /// one strike left, which is exactly what the cheaper second hint does —
    /// offering the dearer bundle for the same result would be a trap.
    var canBuyFiftyFifty: Bool { !hasAnswered && hintsUsed == 0 && hintsPossible >= 2 }

    /// Strikes wrong answers until two choices remain.
    func revealFiftyFifty() {
        guard canBuyFiftyFifty else { return }
        let wrong = currentQuestion.options.indices
            .filter { $0 != currentQuestion.correctIndex }
        eliminated = Set(wrong.shuffled().prefix(hintsPossible))
        persist()
    }

    func next() {
        guard hasAnswered else { return }
        if isLastQuestion {
            isFinished = true
            // A finished level is banked by the result screen, so there is
            // nothing left to resume. Clearing it here also means a child
            // who closes the app on the result screen does not reopen into
            // a fresh attempt.
            QuizResume.finished(islandID: island.id, level: level.number)
            return
        }
        currentIndex += 1
        selectedOption = nil
        hasAnswered = false
        eliminated = []
        clue = nil
        persist()
    }

    func restart() {
        currentIndex = 0
        score = 0
        selectedOption = nil
        hasAnswered = false
        isFinished = false
        results = []
        picks = []
        eliminated = []
        clue = nil
        QuizResume.discard(islandID: island.id, level: level.number)
    }

    // MARK: - Leaving and coming back

    /// Writes the round as it stands, so it survives the app being closed.
    ///
    /// iOS closes apps in the background whenever it needs the memory — this
    /// one carries a lot of artwork, so that can be minutes — and a child
    /// who answered seven questions should not come back to question one.
    private func persist() {
        guard !isFinished else { return }
        QuizResume.save(QuizResume.Snapshot(
            islandID: island.id,
            level: level.number,
            currentIndex: currentIndex,
            score: score,
            results: results,
            picks: picks,
            selectedOption: selectedOption,
            hasAnswered: hasAnswered,
            eliminated: eliminated.sorted(),
            clue: clue,
            prompt: currentQuestion.prompt))
    }

    /// Puts a saved round back, but only if it still fits the level.
    ///
    /// An update can change a level's questions. Rather than drop a child
    /// into the middle of a level that no longer matches what was saved —
    /// a different question, or a score that does not add up — the save is
    /// thrown away and the level simply starts from the top.
    private func restore(_ saved: QuizResume.Snapshot) {
        let fits: Bool = {
            guard questions.indices.contains(saved.currentIndex) else { return false }
            let question = questions[saved.currentIndex]
            guard question.prompt == saved.prompt else { return false }
            guard saved.results.count == saved.currentIndex + (saved.hasAnswered ? 1 : 0),
                  saved.score == saved.results.filter({ $0 }).count else { return false }
            if saved.hasAnswered {
                guard let pick = saved.selectedOption,
                      question.options.indices.contains(pick),
                      question.isCorrect(pick) == saved.results.last else { return false }
            }
            return saved.eliminated.allSatisfy {
                question.options.indices.contains($0) && $0 != question.correctIndex
            }
        }()

        guard fits else {
            QuizResume.discard(islandID: island.id, level: level.number)
            return
        }
        currentIndex = saved.currentIndex
        score = saved.score
        results = saved.results
        // Saves made before picks were remembered have none; the review then
        // shows the right answer without naming the one that was tapped.
        if let savedPicks = saved.picks, savedPicks.count == saved.results.count {
            picks = savedPicks
        } else {
            picks = Array(repeating: nil, count: saved.results.count)
            if saved.hasAnswered, !picks.isEmpty { picks[picks.count - 1] = saved.selectedOption }
        }
        selectedOption = saved.hasAnswered ? saved.selectedOption : nil
        hasAnswered = saved.hasAnswered
        eliminated = Set(saved.eliminated)
        clue = saved.clue
    }
}

// MARK: - Saved rounds

/// Half-played levels, kept on the phone so a round survives the app being
/// closed.
///
/// One save per level, so leaving Dino Valley level 3 halfway and playing
/// something else does not cost the Dino Valley progress. The app also
/// remembers which level's screen was open when it went away, so that if iOS
/// closed it in the background the child is taken straight back there.
enum QuizResume {

    struct Snapshot: Codable, Equatable {
        let islandID: Int
        let level: Int
        let currentIndex: Int
        let score: Int
        let results: [Bool]
        /// Answers tapped so far. Optional so saves written by 1.0.1, which
        /// did not have it, still load.
        var picks: [Int?]? = nil
        let selectedOption: Int?
        let hasAnswered: Bool
        let eliminated: [Int]
        let clue: String?
        /// The question that was showing, to notice if an update changed it.
        let prompt: String
    }

    private static let savesKey = "quizspark.quiz.inProgress.v1"
    private static let openKey  = "quizspark.quiz.openWhenLeft.v1"
    private static var defaults: UserDefaults { .standard }

    private static func key(_ islandID: Int, _ level: Int) -> String { "\(islandID)-\(level)" }

    private static func all() -> [String: Snapshot] {
        guard let data = defaults.data(forKey: savesKey),
              let saves = try? JSONDecoder().decode([String: Snapshot].self, from: data)
        else { return [:] }
        return saves
    }

    private static func write(_ saves: [String: Snapshot]) {
        if let data = try? JSONEncoder().encode(saves) {
            defaults.set(data, forKey: savesKey)
        }
    }

    static func load(islandID: Int, level: Int) -> Snapshot? {
        all()[key(islandID, level)]
    }

    /// Saves a round and marks its level as the one on screen.
    static func save(_ snapshot: Snapshot) {
        var saves = all()
        let k = key(snapshot.islandID, snapshot.level)
        saves[k] = snapshot
        write(saves)
        defaults.set(k, forKey: openKey)
    }

    /// Throws a level's save away — Play Again, or a save that no longer fits.
    static func discard(islandID: Int, level: Int) {
        var saves = all()
        saves[key(islandID, level)] = nil
        write(saves)
    }

    /// A level was finished: nothing to resume, and nothing to reopen.
    static func finished(islandID: Int, level: Int) {
        discard(islandID: islandID, level: level)
        if defaults.string(forKey: openKey) == key(islandID, level) {
            defaults.removeObject(forKey: openKey)
        }
    }

    /// The child closed the level themselves with the ✕. Their place in it is
    /// kept for when they tap that level again, but the app should not open
    /// it on its own next time — they chose to leave.
    static func leftOnPurpose() {
        defaults.removeObject(forKey: openKey)
    }

    /// The level whose screen was open when the app went away, if it still
    /// has a round to resume. Read once, when the app starts.
    static func levelToReopen() -> LevelRoute? {
        guard let k = defaults.string(forKey: openKey), all()[k] != nil else { return nil }
        let parts = k.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return LevelRoute(islandID: parts[0], levelNumber: parts[1])
    }

    /// Wipes every saved round, for a full reset.
    static func discardAll() {
        defaults.removeObject(forKey: savesKey)
        defaults.removeObject(forKey: openKey)
    }
}
