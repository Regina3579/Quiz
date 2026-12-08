//
//  ProQuizViewModel.swift
//  QuizApp
//
//  Drives one Pro Challenge round. Unlike the island levels, a Pro round
//  can be racing a clock, can end the moment an answer is wrong, and can
//  pay out more gems the longer a streak runs.
//

import SwiftUI

@MainActor
final class ProQuizViewModel: ObservableObject {

    let mode: ProMode
    /// The island being tested, for Category Master only.
    let island: Island?

    @Published private(set) var questions: [Question] = []
    @Published private(set) var currentIndex = 0
    @Published private(set) var score = 0
    @Published private(set) var selectedOption: Int?
    @Published private(set) var hasAnswered = false
    @Published private(set) var isFinished = false

    /// Per-question record, used for the recap row on the results screen.
    @Published private(set) var results: [Bool] = []

    /// The answer tapped for each question faced, lined up with `results`.
    /// Nil where the clock ran out first.
    @Published private(set) var picks: [Int?] = []

    /// How many correct answers in a row right now.
    @Published private(set) var streak = 0
    /// The best streak reached during the round.
    @Published private(set) var bestStreak = 0

    /// Seconds left on the current question (timed modes only).
    @Published private(set) var timeRemaining = 0
    /// True when the round stopped early because of a wrong answer.
    @Published private(set) var endedEarly = false
    /// True when the last question ran out of time rather than being answered.
    @Published private(set) var timedOut = false

    private var timer: Timer?

    init(mode: ProMode, island: Island? = nil) {
        self.mode = mode
        self.island = island
        self.questions = ProQuestions.draw(for: mode, islandID: island?.id)
        resetClock()
    }

    // The clock is torn down from the view's onDisappear rather than deinit:
    // a nonisolated deinit cannot touch main-actor state.

    // MARK: - Derived state

    var currentQuestion: Question {
        // Guarded so a short or empty draw can never crash a round.
        guard questions.indices.contains(currentIndex) else {
            return Question(prompt: "—", options: ["—", "—", "—", "—"], correctIndex: 0)
        }
        return questions[currentIndex]
    }

    var totalQuestions: Int { questions.count }
    var isLastQuestion: Bool { currentIndex >= totalQuestions - 1 }
    var isTimed: Bool { mode.secondsPerQuestion != nil }

    var progress: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(currentIndex) / Double(totalQuestions)
    }

    /// How many questions were actually faced (a Perfect Run can stop early).
    var questionsFaced: Int { results.count }

    var isPerfect: Bool {
        score == totalQuestions && totalQuestions > 0
    }

    /// The full payout for the round, worked out by the same rules the
    /// adventure map uses. The completion bonus is paid for finishing, so a
    /// Perfect Run that ended early does not collect it.
    var reward: GemReward {
        GemRules.reward(results: results,
                          correct: score,
                          total: totalQuestions,
                          streakMultiplier: mode.streakMultiplier,
                          awardsStreakBonuses: mode.awardsStreakBonuses,
                          perfectBonus: mode.perfectBonus,
                          completionBonus: finished ? mode.completionBonus : 0)
    }

    var totalGems: Int { reward.total }

    /// True once the child has faced every question in the round.
    private var finished: Bool { results.count >= totalQuestions }

    /// The questions answered wrongly (or timed out) this round, for
    /// "Learn From Mistakes".
    var mistakes: [Mistake] {
        Mistake.of(questions: questions, results: results, picks: picks,
                   nilPickIsTimeout: isTimed)
    }

    /// The live streak multiplier, for the badge on screen.
    var streakMultiplier: Int { mode.streakMultiplier }

    // MARK: - Playing

    func select(_ index: Int) {
        guard !hasAnswered, !isFinished else { return }
        stopClock()

        selectedOption = index
        hasAnswered = true

        let correct = currentQuestion.isCorrect(index)
        record(correct: correct, pick: index)

        if correct {
            Sound.correct()
        } else {
            Sound.wrong()
            if mode.endsOnWrongAnswer {
                // Perfect Run is over the moment an answer is wrong. The
                // explanation still shows first, so there is something to
                // learn from the slip.
                endedEarly = true
            }
        }
    }

    /// Called when the clock reaches zero — counts as a missed question.
    private func handleTimeout() {
        guard !hasAnswered, !isFinished else { return }
        stopClock()
        timedOut = true
        selectedOption = nil
        hasAnswered = true
        record(correct: false, pick: nil)
        Sound.wrong()
        if mode.endsOnWrongAnswer { endedEarly = true }
    }

    private func record(correct: Bool, pick: Int?) {
        results.append(correct)
        picks.append(pick)
        if correct {
            score += 1
            streak += 1
            bestStreak = max(bestStreak, streak)
        } else {
            streak = 0
        }
    }

    func next() {
        guard hasAnswered else { return }

        if endedEarly || isLastQuestion {
            finish()
            return
        }

        currentIndex += 1
        selectedOption = nil
        hasAnswered = false
        timedOut = false
        resetClock()
        startClock()
    }

    private func finish() {
        stopClock()
        isFinished = true
    }

    /// Quits the round early without banking anything.
    func abandon() { stopClock() }

    func restart() {
        stopClock()
        questions = ProQuestions.draw(for: mode, islandID: island?.id)
        currentIndex = 0
        score = 0
        selectedOption = nil
        hasAnswered = false
        isFinished = false
        results = []
        picks = []
        streak = 0
        bestStreak = 0
        endedEarly = false
        timedOut = false
        resetClock()
        startClock()
    }

    // MARK: - The clock

    /// Starts counting down. Call when the round's first question appears.
    func startClock() {
        guard let seconds = mode.secondsPerQuestion, !isFinished else { return }
        timer?.invalidate()
        timeRemaining = seconds
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stopClock() {
        timer?.invalidate()
        timer = nil
    }

    private func resetClock() {
        timeRemaining = mode.secondsPerQuestion ?? 0
    }

    private func tick() {
        guard !hasAnswered, !isFinished else { return }
        if timeRemaining > 0 { timeRemaining -= 1 }
        if timeRemaining == 0 { handleTimeout() }
    }
}
