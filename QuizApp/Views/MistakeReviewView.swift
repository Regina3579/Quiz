//
//  MistakeReviewView.swift
//  QuizApp
//
//  "Learn From Mistakes", opened from the end of a level, a Daily Challenge
//  or a Pro round when some answers were wrong.
//
//  First a list: each missed question with the child's answer, the right one
//  and the "Did you know?" fact behind it. Then "Try Them Again" plays just
//  those questions once more, on the same question scroll and answer pills as
//  the real game. Practice earns no gems, buys no hints and changes no
//  progress, so it is safe to repeat as often as the child likes. At the end,
//  any still wrong can be tried again.
//
//  It is laid over the result screen rather than replacing it, so the result
//  (and the gems it already banked) is never rebuilt or banked twice.
//

import SwiftUI

struct MistakeReviewView<Background: View>: View {
    let mistakes: [Mistake]
    /// The island's or the Pro mode's colour, for the "Did you know?" heading.
    let accent: Color
    let scene: Background
    let onClose: () -> Void

    /// Nil while the list is showing; otherwise the questions being practised.
    @State private var practice: [Mistake]?
    /// Bumped for every new practice round, so it always starts fresh.
    @State private var round = 0

    init(mistakes: [Mistake], accent: Color,
         @ViewBuilder background: () -> Background,
         onClose: @escaping () -> Void) {
        self.mistakes = mistakes
        self.accent = accent
        self.scene = background()
        self.onClose = onClose
    }

    var body: some View {
        ZStack {
            scene
                .ignoresSafeArea()

            if let current = practice, !current.isEmpty {
                MistakePractice(questions: current,
                                accent: accent,
                                onAgain: { stillWrong in show(stillWrong) },
                                onList: { show(nil) },
                                onClose: onClose)
                    .id(round)
                    .transition(.opacity)
            } else {
                MistakeList(mistakes: mistakes,
                            accent: accent,
                            onPractice: { show(mistakes) },
                            onClose: onClose)
                    .transition(.opacity)
            }
        }
        // Nothing underneath can be tapped through it.
        .contentShape(Rectangle())
    }

    private func show(_ questions: [Mistake]?) {
        withAnimation(.easeInOut(duration: 0.25)) {
            if questions != nil { round += 1 }
            practice = questions
        }
    }
}

// MARK: - The result-screen button

/// "Learn My 3 Mistakes", shown on a result screen when a round had wrong
/// answers.
struct LearnMistakesButton: View {
    let count: Int
    let width: CGFloat
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            GlossyPill(text: count == 1 ? "Learn My 1 Mistake" : "Learn My \(count) Mistakes",
                       icon: "book.fill", face: GlossyPill.orange, width: width)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHint("Shows the right answers, then lets you try those questions again.")
    }
}

// MARK: - The list

private struct MistakeList: View {
    let mistakes: [Mistake]
    let accent: Color
    let onPractice: () -> Void
    let onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            // Capped so the cards and buttons stay a sensible size on an iPad.
            let w = min(geo.size.width, 600)

            ZStack(alignment: .topLeading) {
                ReviewScrim()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        header(w)

                        ForEach(mistakes) { mistake in
                            MistakeCard(mistake: mistake, accent: accent)
                        }

                        VStack(spacing: w * 0.028) {
                            Button { Haptics.play(.light); onPractice() } label: {
                                GlossyPill(text: "Try Them Again", icon: "arrow.counterclockwise",
                                           face: GlossyPill.pink, width: w, big: true)
                            }
                            .buttonStyle(PressableButtonStyle())

                            Button { Haptics.play(.light); onClose() } label: {
                                GlossyPill(text: "Back to Results", icon: "star.fill",
                                           face: GlossyPill.blue, width: w)
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                        .padding(.top, 6)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 52)
                    .padding(.bottom, 28)
                    .frame(maxWidth: w)
                    .frame(maxWidth: .infinity)
                }

                CloseCircle(action: onClose)
                    .padding(.leading, 16)
                    .padding(.top, 6)
            }
        }
    }

    private var subtitle: String {
        let count = mistakes.count == 1 ? "1 question" : "\(mistakes.count) questions"
        return "\(count) to learn again. Read each one, then try them again!"
    }

    private func header(_ w: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text("📖")
                .font(.system(size: 42))
                .accessibilityHidden(true)
            ResultLine(pieces: [("Learn From Mistakes", true)], size: w * 0.078)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(Theme.bold(15))
                .foregroundColor(.white.opacity(0.92))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One missed question: the prompt, the child's answer, the right answer and
/// the fact behind it.
private struct MistakeCard: View {
    let mistake: Mistake
    let accent: Color

    var body: some View {
        let question = mistake.question

        VStack(alignment: .leading, spacing: 10) {
            Text("Question \(mistake.number)")
                .font(Theme.bold(13))
                .foregroundColor(Theme.inkSoft)

            Text(question.prompt)
                .font(Theme.bold(18))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if mistake.timedOut {
                AnswerLine(correct: false, label: "Your answer", text: "⏱ Time ran out")
            } else if let picked = mistake.picked {
                AnswerLine(correct: false, label: "Your answer", text: question.options[picked])
            }
            AnswerLine(correct: true, label: "Right answer", text: question.correctAnswer)

            if let fact = question.explanation {
                HStack(alignment: .top, spacing: 8) {
                    Text("💡").font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Did you know?")
                            .font(Theme.bold(14))
                            .foregroundColor(accent)
                        Text(fact)
                            .font(Theme.medium(15))
                            .foregroundColor(Theme.ink)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.didYouKnow))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bubbleCard(cornerRadius: 22, fill: .white)
        .accessibilityElement(children: .combine)
    }
}

/// A green line for the right answer, or a red one for the child's pick, with
/// the same tick or cross as the result screen.
private struct AnswerLine: View {
    let correct: Bool
    let label: String
    let text: String

    private static let rightLabel = Color(red: 0.118, green: 0.541, blue: 0.227)
    private static let wrongLabel = Color(red: 0.776, green: 0.184, blue: 0.235)

    var body: some View {
        let ring = correct ? Theme.correct : Theme.incorrect
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        HStack(spacing: 10) {
            ResultMark(right: correct, size: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(Theme.bold(12))
                    .foregroundColor(correct ? Self.rightLabel : Self.wrongLabel)
                Text(text)
                    .font(Theme.bold(16))
                    .foregroundColor(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(shape.fill(ring.opacity(0.12)))
        .overlay(shape.stroke(ring, lineWidth: 2))
    }
}

// MARK: - Practice

/// The missed questions again, on the normal quiz layout. No gems, no hints,
/// no saving.
private struct MistakePractice: View {
    let questions: [Mistake]
    let accent: Color
    let onAgain: ([Mistake]) -> Void
    let onList: () -> Void
    let onClose: () -> Void

    @State private var index = 0
    @State private var selected: Int?
    @State private var stillWrong: [Mistake] = []
    @State private var finished = false
    @State private var expanded = false

    /// The close button, the heading and the progress bar.
    private static let topBarHeight: CGFloat = 58

    private var current: Mistake { questions[min(index, questions.count - 1)] }
    private var question: Question { current.question }
    private var isLast: Bool { index >= questions.count - 1 }

    var body: some View {
        ZStack {
            if finished {
                PracticeDone(total: questions.count,
                             stillWrong: stillWrong,
                             onAgain: { onAgain(stillWrong) },
                             onList: onList,
                             onClose: onClose)
                    .transition(.opacity)
            } else {
                playfield
                    .transition(.opacity)
            }

            if expanded, !finished, let fact = question.explanation {
                ExplanationSheet(text: fact, accent: accent) {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded = false }
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: expanded)
    }

    private var playfield: some View {
        GeometryReader { geo in
            let layout = QuizScreenLayout(size: geo.size, topBarHeight: Self.topBarHeight)

            VStack(spacing: layout.gap) {
                topBar
                    .frame(height: Self.topBarHeight)

                QuestionPanel(prompt: question.prompt)
                    .id(index)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)))
                    .frame(width: layout.panelWidth, height: layout.panelHeight)

                VStack(spacing: layout.optionsSpacing) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { pair in
                        AnswerButton(text: pair.element,
                                     index: pair.offset,
                                     hasAnswered: selected != nil,
                                     selectedOption: selected,
                                     correctIndex: question.correctIndex) {
                            choose(pair.offset)
                        }
                    }
                }
                .id(index)
                .frame(width: layout.optionsWidth)

                strip
                    .frame(height: layout.explanationHeight)

                nextButton
                    .frame(height: layout.nextHeight)
            }
            .padding(.horizontal, 20)
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: index)
        }
    }

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                CloseCircle(action: onList)
                Text("🔁  Try Again")
                    .font(Theme.bold(16))
                    .foregroundColor(.white)
                Spacer()
                Text("\(index + 1)/\(questions.count)")
                    .font(Theme.bold(15))
                    .foregroundColor(.white)
            }
            ProgressBar(value: Double(index) / Double(max(1, questions.count)))
        }
    }

    /// Before an answer, a reminder that this is only practice; after it, the
    /// "Did you know?" fact. The strip keeps its height either way, so the
    /// answers never move under the child's finger.
    @ViewBuilder
    private var strip: some View {
        if selected != nil, let fact = question.explanation {
            ExplanationCard(text: fact, accent: accent,
                            expand: { expanded = true })
                .transition(.opacity)
        } else if selected == nil {
            HStack(spacing: 8) {
                Text("🧠").font(.system(size: 17))
                Text("Practice time: no gems, no pressure. You can do it!")
                    .font(Theme.medium(13))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.didYouKnow))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.star.opacity(0.7), lineWidth: 2))
        } else {
            Color.clear
        }
    }

    private var nextButton: some View {
        Button {
            Haptics.play(.light)
            expanded = false
            withAnimation(.easeInOut(duration: 0.25)) {
                if isLast {
                    finished = true
                } else {
                    index += 1
                    selected = nil
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(isLast ? "See How I Did" : "Next")
                    .font(Theme.bold(18))
                Image(systemName: "arrow.right.circle.fill").font(.title2)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.nextButton))
            .shadow(color: .black.opacity(0.2), radius: 8, y: 5)
        }
        .buttonStyle(PressableButtonStyle())
        .opacity(selected == nil ? 0 : 1)
        .disabled(selected == nil)
        .animation(.easeOut(duration: 0.25), value: selected)
    }

    private func choose(_ option: Int) {
        guard selected == nil else { return }
        withAnimation { selected = option }
        if question.isCorrect(option) {
            Sound.correct()
        } else {
            Sound.wrong()
            stillWrong.append(current)
        }
    }
}

/// How the practice went, and what to do next.
private struct PracticeDone: View {
    let total: Int
    let stillWrong: [Mistake]
    let onAgain: () -> Void
    let onList: () -> Void
    let onClose: () -> Void

    @State private var celebrate = false

    private var allFixed: Bool { stillWrong.isEmpty }
    private var fixed: Int { total - stillWrong.count }

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, 600)

            ZStack {
                ReviewScrim()

                VStack(spacing: 16) {
                    Text(allFixed ? "🌟" : "💪")
                        .font(.system(size: 72))
                        .accessibilityHidden(true)
                    ResultLine(pieces: [(allFixed ? "You Learned Them All!"
                                                  : "You fixed \(fixed) of \(total)!", true)],
                               size: w * 0.078)
                        .accessibilityAddTraits(.isHeader)
                    Text(allFixed ? "Brilliant! Every one of those questions is right now."
                                  : "Great effort! Read the tricky ones once more, then try again.")
                        .font(Theme.bold(16))
                        .foregroundColor(.white.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: w * 0.028) {
                        if !allFixed {
                            Button { Haptics.play(.light); onAgain() } label: {
                                GlossyPill(text: stillWrong.count == 1 ? "Try the Tricky One Again"
                                                                       : "Try the Tricky Ones Again",
                                           icon: "arrow.counterclockwise",
                                           face: GlossyPill.pink, width: w, big: true)
                            }
                            .buttonStyle(PressableButtonStyle())

                            Button { Haptics.play(.light); onList() } label: {
                                GlossyPill(text: "Read the Answers", icon: "book.fill",
                                           face: GlossyPill.orange, width: w)
                            }
                            .buttonStyle(PressableButtonStyle())
                        }

                        Button { Haptics.play(.light); onClose() } label: {
                            GlossyPill(text: "Back to Results", icon: "star.fill",
                                       face: GlossyPill.blue, width: w, big: allFixed)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: w)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if allFixed {
                    ConfettiView(isActive: celebrate)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                celebrate = true
                if allFixed { Haptics.play(.success) }
            }
        }
    }
}

// MARK: - Small shared pieces

/// A dark wash over the scene, so white wording reads on any island.
private struct ReviewScrim: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: .black.opacity(0.55), location: 0.00),
            .init(color: .black.opacity(0.74), location: 0.22),
            .init(color: .black.opacity(0.76), location: 0.72),
            .init(color: .black.opacity(0.58), location: 1.00)
        ], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }
}

/// The round ✕ used across the game to leave a screen.
private struct CloseCircle: View {
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            Image(systemName: "xmark")
                .font(Theme.bold(16))
                .foregroundColor(.white)
                .padding(8)
                .background(Circle().fill(Color.white.opacity(0.25)))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("Close")
    }
}
