//
//  Mistake.swift
//  QuizApp
//
//  One question the child got wrong in a round, kept so the result screen can
//  offer "Learn From Mistakes": what they picked, what was right, and the
//  "Did you know?" fact behind it.
//

import Foundation

struct Mistake: Identifiable {
    /// 1-based place in the round, as in "Question 4".
    let number: Int
    let question: Question
    /// The answer the child tapped. Nil when the clock ran out, or when the
    /// round was saved by an older version that did not keep picks.
    let picked: Int?
    /// The clock beat them to it (timed Pro rounds only).
    let timedOut: Bool

    var id: Int { number }

    /// The wrong answers of a round, in the order they were played.
    ///
    /// `picks` lines up with `results`, one entry per question faced. A nil
    /// pick only counts as a timeout when `nilPickIsTimeout` is set, which is
    /// true for the timed Pro modes and false for the island levels.
    static func of(questions: [Question],
                   results: [Bool],
                   picks: [Int?],
                   nilPickIsTimeout: Bool) -> [Mistake] {
        results.indices.compactMap { i in
            guard !results[i], questions.indices.contains(i) else { return nil }
            let question = questions[i]
            // Only a real wrong answer is shown as "Your answer"; anything
            // else (missing, out of range, or somehow the right one) is left
            // out rather than shown wrongly.
            var pick: Int? = nil
            if picks.indices.contains(i), let p = picks[i],
               question.options.indices.contains(p), p != question.correctIndex {
                pick = p
            }
            return Mistake(number: i + 1,
                           question: question,
                           picked: pick,
                           timedOut: pick == nil && nilPickIsTimeout)
        }
    }
}
