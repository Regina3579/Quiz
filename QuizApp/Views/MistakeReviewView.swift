//
//  MistakeReviewView.swift
//  QuizApp
//
//  "Review Wrong Answers": opened from a result screen, it goes back over
//  every question the round got wrong, one at a time, and lets the child
//  have another go.
//
//  The answer they picked the first time is already marked — "You picked
//  this" — so they are choosing among the others, not repeating the slip.
//  A wrong second try is crossed out and they go again; a right one cheers
//  and opens the "Did you know?" fact. Anyone stuck can tap "Show me the
//  answer". Nothing here earns or costs gems: it is for learning, and a
//  child should never feel there is a price on looking back.
//

import SwiftUI

/// One question a round got wrong.
struct Mistake: Identifiable {
    /// 1-based position in the round, which also makes it unique.
    let number: Int
    let question: Question
    /// The answer tapped, or nil when none was (the clock ran out, or a save
    /// from before answers were remembered).
    let picked: Int?
    /// True when the clock ran out before anything was tapped.
    let timedOut: Bool

    var id: Int { number }

    /// The wrong ones from a round, in the order they were asked.
    static func list(questions: [Question], results: [Bool], picks: [Int?],
                     unansweredMeansTimeUp: Bool = false) -> [Mistake] {
        results.indices.compactMap { i in
            guard !results[i], questions.indices.contains(i) else { return nil }
            let question = questions[i]
            let pick = picks.indices.contains(i) ? picks[i] : nil
            let valid = pick.flatMap { question.options.indices.contains($0) ? $0 : nil }
            return Mistake(number: i + 1, question: question, picked: valid,
                           timedOut: valid == nil && unansweredMeansTimeUp)
        }
    }
}

struct MistakeReviewView: View {
    let mistakes: [Mistake]
    /// The colours of the island or mode the round came from.
    let palette: Island.Palette
    /// Shown small at the top: the island and level, or the mode.
    let subtitle: String
    let onClose: () -> Void

    @State private var index = 0
    /// Second-try answers that were wrong, for the question showing now.
    @State private var triedWrong: Set<Int> = []
    @State private var solved = false
    @State private var revealed = false
    /// Questions put right on the second try (not by "Show me").
    @State private var fixedCount = 0
    @State private var finished = false

    private var current: Mistake { mistakes[index] }
    private var isDone: Bool { solved || revealed }
    private var isLast: Bool { index == mistakes.count - 1 }

    var body: some View {
        ZStack {
            palette.gradient.ignoresSafeArea()
            Color.black.opacity(0.18).ignoresSafeArea()

            VStack(spacing: 14) {
                header
                if finished || mistakes.isEmpty {
                    Spacer(minLength: 0)
                    doneCard
                    Spacer(minLength: 0)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 14) {
                                questionCard
                                answers
                                if isDone {
                                    factCard.id("fact")
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.bottom, 12)
                            .id(index)
                            .transition(.asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)))
                        }
                        .onChange(of: isDone) { done in
                            guard done else { return }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                withAnimation { proxy.scrollTo("fact", anchor: .bottom) }
                            }
                        }
                    }
                    footer
                }
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Top

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    Haptics.play(.light)
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(.white.opacity(0.25)))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Back to results")

                Spacer()

                VStack(spacing: 2) {
                    Text("Learn from Mistakes")
                        .font(Theme.display(22))
                    Text(subtitle)
                        .font(Theme.medium(14))
                        .opacity(0.85)
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

                Spacer()
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.horizontal, 16)

            if !finished && mistakes.count > 1 {
                HStack(spacing: 7) {
                    ForEach(mistakes.indices, id: \.self) { i in
                        Capsule()
                            .fill(i < index || (i == index && isDone)
                                  ? Theme.star : .white.opacity(i == index ? 0.85 : 0.35))
                            .frame(width: i == index ? 22 : 10, height: 10)
                    }
                }
                .animation(.spring(response: 0.35), value: index)
            }
        }
    }

    // MARK: - The question

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Question \(current.number)")
                    .font(Theme.bold(14))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.end))
                Spacer()
                Text(mistakes.count > 1 ? "\(index + 1) of \(mistakes.count)" : "1 to learn")
                    .font(Theme.bold(14))
                    .foregroundColor(Theme.inkSoft)
            }

            Text(current.question.prompt)
                .font(Theme.bold(21))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(prompt)
                .font(Theme.medium(15))
                .foregroundColor(promptColor)
                .fixedSize(horizontal: false, vertical: true)
                .animation(.easeInOut(duration: 0.2), value: prompt)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(.white))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 8)
    }

    /// The little line under the question that talks the child through it.
    private var prompt: String {
        if solved { return triedWrong.isEmpty ? "Yes! You got it this time! 🎉" : "Yes! You worked it out! 🎉" }
        if revealed { return "Here is the right answer. Now you know it! 💡" }
        if !triedWrong.isEmpty { return "Not quite — try another one!" }
        if current.timedOut { return "⏰ Time ran out on this one. Can you find the right answer?" }
        if current.picked != nil { return "Can you find the right answer this time?" }
        return "Can you find the right answer?"
    }

    private var promptColor: Color {
        if solved { return Theme.correct.opacity(0.95) }
        if !triedWrong.isEmpty && !revealed { return Theme.incorrect }
        return Theme.inkSoft
    }

    // MARK: - The answers

    private var answers: some View {
        VStack(spacing: 10) {
            ForEach(current.question.options.indices, id: \.self) { i in
                answerRow(i)
            }
            if !isDone {
                Button {
                    Haptics.play(.light)
                    withAnimation(.spring(response: 0.4)) { revealed = true }
                } label: {
                    Text("Show me the answer")
                        .font(Theme.bold(15))
                        .underline()
                        .foregroundColor(.white)
                        .padding(.vertical, 6)
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }

    private enum RowState { case open, firstPick, triedWrong, right, faded }

    private func state(of i: Int) -> RowState {
        let isRight = i == current.question.correctIndex
        if isDone { return isRight ? .right : (i == current.picked ? .firstPick : (triedWrong.contains(i) ? .triedWrong : .faded)) }
        if i == current.picked { return .firstPick }
        if triedWrong.contains(i) { return .triedWrong }
        return .open
    }

    private func answerRow(_ i: Int) -> some View {
        let state = state(of: i)
        let letter = String(UnicodeScalar(UInt8(65 + i)))
        let tappable = state == .open && !isDone

        let fill: Color = {
            switch state {
            case .right: return Theme.correct.opacity(0.16)
            case .firstPick, .triedWrong: return Theme.incorrect.opacity(0.10)
            default: return .white
            }
        }()
        let border: Color = {
            switch state {
            case .right: return Theme.correct
            case .firstPick, .triedWrong: return Theme.incorrect.opacity(0.75)
            default: return .white
            }
        }()

        return Button {
            choose(i)
        } label: {
            HStack(spacing: 12) {
                Text(letter)
                    .font(Theme.display(17))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(badgeColor(state)))

                VStack(alignment: .leading, spacing: 3) {
                    Text(current.question.options[i])
                        .font(Theme.bold(18))
                        .foregroundColor(Theme.ink)
                        .strikethrough(state == .triedWrong || (state == .firstPick && !isDone),
                                       color: Theme.incorrect.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    if state == .firstPick {
                        Text("You picked this")
                            .font(Theme.bold(12))
                            .foregroundColor(Theme.incorrect)
                    }
                }
                Spacer(minLength: 4)

                switch state {
                case .right:
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(Theme.correct)
                case .firstPick, .triedWrong:
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Theme.incorrect)
                default:
                    EmptyView()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(fill).background(
                RoundedRectangle(cornerRadius: 18).fill(.white)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(border, lineWidth: 3))
            .opacity(state == .faded ? 0.55 : 1)
            .shadow(color: state == .right ? Theme.correct.opacity(0.5) : .black.opacity(0.08),
                    radius: state == .right ? 10 : 6, y: 4)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!tappable)
    }

    private func badgeColor(_ state: RowState) -> Color {
        switch state {
        case .right: return Theme.correct
        case .firstPick, .triedWrong: return Theme.incorrect
        case .faded: return Theme.inkSoft.opacity(0.6)
        case .open: return palette.end
        }
    }

    private func choose(_ i: Int) {
        guard !isDone, i != current.picked, !triedWrong.contains(i) else { return }
        if current.question.isCorrect(i) {
            Sound.correct()
            withAnimation(.spring(response: 0.4)) {
                solved = true
                fixedCount += 1
            }
        } else {
            Sound.wrong()
            withAnimation(.easeInOut(duration: 0.2)) { _ = triedWrong.insert(i) }
        }
    }

    // MARK: - The fact

    @ViewBuilder
    private var factCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("💡").font(.system(size: 22))
                Text("Did you know?")
                    .font(Theme.display(18))
                    .foregroundColor(palette.end)
            }
            if let fact = current.question.explanation, !fact.isEmpty {
                Text(fact)
                    .font(Theme.medium(16))
                    .foregroundColor(Theme.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.didYouKnow))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius)
            .strokeBorder(Theme.star, lineWidth: 2))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 8)
    }

    // MARK: - Bottom

    private var footer: some View {
        Button {
            Haptics.play(.light)
            advance()
        } label: {
            HStack(spacing: 8) {
                Text(isLast ? "All Done!" : "Next Mistake")
                Image(systemName: isLast ? "checkmark" : "arrow.right")
            }
            .font(Theme.display(20))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.nextButton))
            .shadow(color: .black.opacity(0.18), radius: 8, y: 5)
        }
        .buttonStyle(PressableButtonStyle())
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
        .opacity(isDone ? 1 : 0)
        .disabled(!isDone)
        .animation(.easeInOut(duration: 0.2), value: isDone)
    }

    private func advance() {
        if isLast {
            if fixedCount > 0 { Haptics.play(.success) }
            withAnimation(.spring(response: 0.45)) { finished = true }
            return
        }
        withAnimation(.easeInOut(duration: 0.3)) {
            index += 1
            triedWrong = []
            solved = false
            revealed = false
        }
    }

    // MARK: - The end

    private var doneCard: some View {
        let name = Player.name
        let total = mistakes.count
        let headline: String = {
            if total == 0 { return "No mistakes to learn!" }
            if fixedCount == total { return name.isEmpty ? "You fixed them all!" : "You fixed them all, \(name)!" }
            return name.isEmpty ? "Great learning!" : "Great learning, \(name)!"
        }()
        let line: String = {
            if total == 0 { return "Every answer was right." }
            if fixedCount == total {
                return total == 1 ? "You found the right answer on your own."
                                  : "You found all \(total) right answers on your own."
            }
            return "You worked out \(fixedCount) of \(total) by yourself. Now you know them all!"
        }()

        return VStack(spacing: 14) {
            Text(fixedCount == total ? "🌟" : "📚")
                .font(.system(size: 76))
            Text(headline)
                .font(Theme.display(26))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
            Text(line)
                .font(Theme.medium(17))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Play again to win more stars!")
                .font(Theme.bold(16))
                .foregroundColor(palette.end)

            Button {
                Haptics.play(.light)
                onClose()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.uturn.backward")
                    Text("Back to Results")
                }
                .font(Theme.display(19))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(RoundedRectangle(cornerRadius: 20).fill(Theme.nextButton))
            }
            .buttonStyle(PressableButtonStyle())
            .padding(.top, 6)
        }
        .padding(24)
        .frame(maxWidth: 380)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(.white))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 10)
        .padding(.horizontal, 22)
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
}

#Preview {
    MistakeReviewView(
        mistakes: Mistake.list(
            questions: QuizData.jungleKingdom.levels[3].questions,
            results: QuizData.jungleKingdom.levels[3].questions.indices.map { $0 % 3 != 0 },
            picks: QuizData.jungleKingdom.levels[3].questions.map { ($0.correctIndex + 1) % 4 }),
        palette: QuizData.jungleKingdom.palette,
        subtitle: "Jungle Kingdom · Level 4") {}
}
