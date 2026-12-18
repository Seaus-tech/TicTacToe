import SwiftUI

struct TutorialView: View {
    @Binding var isPresented: Bool
    @Binding var difficulty: Int
    let onStartGuidedBotGame: (Int) -> Void

    @State private var practiceBoard: [String] = [
        "O", "", "",
        "",  "", "",
        "",  "", ""
    ]
    @State private var stepIndex: Int = 0
    @State private var lessonCompleted: Bool = false
    @State private var wrongMoveNote: String? = nil

    private struct Lesson {
        let title: String
        let badge: String
        let detail: String
        let board: [String]
        let targetIndex: Int
        let clueText: String
        let successNote: String
    }

    private let lessons: [Lesson] = [
        Lesson(
            title: "1. Opening Defense: Claim the Center",
            badge: "FOUNDATION",
            detail: "When your opponent opens in a corner, taking the center (Row 2, Col 2) controls 4 winning lines and shuts down every diagonal trap.",
            board: ["O", "", "", "", "", "", "", "", ""],
            targetIndex: 4,
            clueText: "Tap the glowing center square (Row 2, Col 2) to control the board.",
            successNote: "Center secured! You now block O’s diagonal and control four lines."
        ),
        Lesson(
            title: "2. Defense First: Block Two-in-a-Row",
            badge: "DEFENSE",
            detail: "Before building your own line, scan all rows, columns, and diagonals. O has two in the top row—block Row 1, Col 3 immediately!",
            board: ["O", "O", "", "", "X", "", "", "", "X"],
            targetIndex: 2,
            clueText: "Tap Row 1, Col 3 to stop O from completing the top row.",
            successNote: "Blocked! Always neutralize your opponent’s immediate threat first."
        ),
        Lesson(
            title: "3. The Triangle Fork (Unstoppable Win)",
            badge: "WINNING TACTIC",
            detail: "You hold the top-left corner and the center while O is stuck on edges. Take the bottom-left corner (Row 3, Col 1) to create TWO threats at once!",
            board: ["X", "O", "", "", "X", "O", "", "", ""],
            targetIndex: 6,
            clueText: "Tap Row 3, Col 1 to threaten both Column 1 and the diagonal.",
            successNote: "Double threat! O can only block one line, guaranteeing your win next turn."
        ),
        Lesson(
            title: "4. Defusing the Opposite-Corner Trap",
            badge: "MASTER DEFENSE",
            detail: "When O holds opposite corners and you hold the center, NEVER play another corner—that gives O a fork! Play an edge (Row 1, Col 2) to force O onto defense.",
            board: ["O", "", "", "", "X", "", "", "", "O"],
            targetIndex: 1,
            clueText: "Tap the top edge (Row 1, Col 2) to threaten Row 3, Col 2.",
            successNote: "Smart edge play! O must block Row 3, Col 2 instead of creating a fork."
        ),
        Lesson(
            title: "5. Closing Out the Win",
            badge: "FINISHER",
            detail: "Your Triangle Fork left O with no way to defend both lines. Strike Row 2, Col 1 to complete Column 1 and win!",
            board: ["X", "O", "", "", "X", "O", "X", "", "O"],
            targetIndex: 3,
            clueText: "Tap Row 2, Col 1 to complete three X’s down the left column.",
            successNote: "Victory! You’ve mastered every core Tic Tac Toe strategy."
        )
    ]

    private let difficultyNames = ["Easy", "Normal", "Medium", "Hard", "Super Hard"]

    private var currentLesson: Lesson {
        lessons[stepIndex]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    headerSection
                    practiceGridSection
                    feedbackSection
                    controlsSection
                    Divider().padding(.vertical, 4)
                    botPracticeSection
                }
                .padding(24)
            }
            .navigationTitle("Interactive Tutorial")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        isPresented = false
                    }
                }
            }
        }
        .frame(minWidth: 480, minHeight: 640)
    }

    private var headerSection: some View {
        let lessonNum = String(stepIndex + 1)
        let totalLessons = String(lessons.count)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(currentLesson.badge)
                    .font(.caption2.weight(.heavy))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.18), in: Capsule())
                    .foregroundStyle(Color.accentColor)

                Text("Lesson " + lessonNum + " of " + totalLessons)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(currentLesson.title)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)

            Text(currentLesson.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
    }

    private var practiceGridSection: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(0..<9) { index in
                practiceCell(for: index)
            }
        }
        .frame(width: 248)
    }

    private func practiceCell(for index: Int) -> some View {
        let token = practiceBoard[index]
        let isTarget = !lessonCompleted && index == currentLesson.targetIndex && token.isEmpty

        return Button {
            guard token.isEmpty, !lessonCompleted else { return }
            if index == currentLesson.targetIndex {
                withAnimation(GameAnimations.piecePlaceSpring) {
                    practiceBoard[index] = "X"
                    wrongMoveNote = nil
                    lessonCompleted = true
                }
            } else {
                let row = String(index / 3 + 1)
                let col = String(index % 3 + 1)
                wrongMoveNote = "Not Row " + row + ", Col " + col + " — try the highlighted green square!"
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                isTarget ? Color.green : Color.primary.opacity(0.14),
                                lineWidth: isTarget ? 2.5 : 1
                            )
                    )

                if !token.isEmpty {
                    Image(systemName: token == "X" ? "xmark" : "circle")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.gradient(for: token))
                } else if isTarget {
                    Image(systemName: "sparkles")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.green)
                }
            }
            .frame(width: 76, height: 76)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var feedbackSection: some View {
        if lessonCompleted {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text(currentLesson.successNote)
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: 440)

                Button(stepIndex < lessons.count - 1 ? "Next Lesson" : "Restart Lessons") {
                    let next = (stepIndex + 1) % lessons.count
                    loadLesson(next)
                }
                .buttonStyle(.borderedProminent)
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: wrongMoveNote == nil ? "lightbulb.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(wrongMoveNote == nil ? .yellow : .orange)
                Text(wrongMoveNote ?? currentLesson.clueText)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: 440)
        }
    }

    private var controlsSection: some View {
        HStack(spacing: 12) {
            Button("Reset Board") {
                loadLesson(stepIndex)
            }
            .buttonStyle(.bordered)

            if !lessonCompleted {
                Button("Skip Lesson") {
                    let next = (stepIndex + 1) % lessons.count
                    loadLesson(next)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var botPracticeSection: some View {
        let safeIdx = max(0, min(4, difficulty - 1))
        let levelTitle = difficultyNames[safeIdx]

        return VStack(spacing: 12) {
            Text("Practice Against Any Bot")
                .font(.headline)

            Text("Start a live match against any AI difficulty with Place Prediction move hints enabled.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                Picker("Bot Difficulty", selection: $difficulty) {
                ForEach(1..<6) { level in
                Text(difficultyNames[level - 1]).tag(level)
                }
                }
                .labelsHidden()
                #if !os(watchOS)
            .pickerStyle(.segmented)
            #endif
                .frame(maxWidth: 420)
                Button {
                isPresented = false
                onStartGuidedBotGame(difficulty)
                } label: {
                Label("Start Guided Bot Game (" + levelTitle + ")", systemImage: "graduationcap.fill")
                .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                }
                }
                private func loadLesson(_ idx: Int) {
                stepIndex = idx
                practiceBoard = lessons[idx].board
                lessonCompleted = false
                wrongMoveNote = nil
                }
                }
