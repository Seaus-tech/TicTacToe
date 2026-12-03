#if os(tvOS)
import SwiftUI

// MARK: - tvOS root
// tvOS uses a focus-engine driven full-screen layout.
// The board cells are focusable buttons navigated with the Siri Remote D-pad.

struct TVContentView: View {
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()
    @State private var showOptions = false

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(white: 0.08), Color(white: 0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            HStack(spacing: 60) {
                // Left: board
                VStack(spacing: 20) {
                    TVStatusView(game: game)
                    TVBoardView(game: game)
                }
                .frame(maxWidth: 640)

                // Right: controls panel
                TVSidePanel(
                    game: game,
                    difficultyManager: difficultyManager,
                    onNewGame: { startNewGame() },
                    onOptions: { showOptions = true }
                )
                .frame(width: 340)
            }
            .padding(60)
        }
        .sheet(isPresented: $showOptions) {
            TVOptionsView(
                difficultyManager: difficultyManager,
                activeMode: game.matchMode,
                onModeChange: { mode in
                    game.matchMode = mode
                    game.humanPiece = "X"
                    game.startNewGame()
                },
                onDifficultyChange: { level in
                    difficultyManager.saveDifficultyToCloud(level: level)
                    game.botLevel = level
                },
                onDismiss: { showOptions = false }
            )
        }
        .onAppear {
            game.matchMode = .bot
            game.botLevel = difficultyManager.selectedLevel
        }
    }

    private func startNewGame() {
        game.matchMode = game.matchMode
        game.botLevel = difficultyManager.selectedLevel
        game.humanPiece = "X"
        game.startNewGame()
    }
}

// MARK: - Status
private struct TVStatusView: View {
    @ObservedObject var game: GameViewModel

    var body: some View {
        Group {
            if let msg = game.resultMessage {
                Text(msg)
                    .font(.title.bold())
                    .foregroundStyle(resultColor)
            } else {
                HStack(spacing: 10) {
                    Circle()
                        .fill(game.currentToken == "X" ? Color.blue : Color.orange)
                        .frame(width: 14, height: 14)
                    Text(game.turnOwnerLabel)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .animation(.default, value: game.resultMessage)
    }

    private var resultColor: Color {
        guard let msg = game.resultMessage else { return .primary }
        if msg.contains("Win") { return .green }
        if msg.contains("Draw") { return .yellow }
        return .primary
    }
}

// MARK: - Board
// Each cell is a focusable button — the focus engine handles D-pad navigation.
private struct TVBoardView: View {
    @ObservedObject var game: GameViewModel

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
            spacing: 8
        ) {
            ForEach(0..<9, id: \.self) { index in
                TVCell(
                    piece: game.board[index],
                    isWinCell: game.winningLine?.contains(index) ?? false,
                    isDisabled: shouldDisable(index),
                    action: { game.humanTapped(index: index) }
                )
                .aspectRatio(1, contentMode: .fit)
            }
        }
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 20))
    }

    private func shouldDisable(_ index: Int) -> Bool {
        !game.board[index].isEmpty ||
        game.isGameOver ||
        (game.matchMode == .bot && game.currentToken == game.botPiece)
    }
}

private struct TVCell: View {
    let piece: String
    let isWinCell: Bool
    let isDisabled: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(cellBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(isWinCell ? winColor : .clear, lineWidth: 4)
                    )
                    .scaleEffect(focused ? 1.06 : 1.0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: focused)

                if !piece.isEmpty {
                    Text(piece)
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(piece == "X" ? .blue : .orange)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .buttonStyle(.plain)
        .focused($focused)
        .disabled(isDisabled)
        .animation(.snappy, value: piece)
        .animation(.easeInOut(duration: 0.3), value: isWinCell)
        // tvOS accessibility
        .accessibilityLabel(piece.isEmpty ? "Empty cell" : piece)
    }

    private var cellBackground: Color {
        if isWinCell { return winColor.opacity(0.2) }
        if focused   { return .white.opacity(0.12) }
        return .white.opacity(0.05)
    }

    private var winColor: Color { piece == "X" ? .blue : .orange }
}

// MARK: - Side panel
private struct TVSidePanel: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var difficultyManager: BotDifficultyManager
    let onNewGame: () -> Void
    let onOptions: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Scores
            VStack(spacing: 12) {
                TVScoreRow(label: "X", value: game.scoreX, color: .blue)
                TVScoreRow(label: "O", value: game.scoreO, color: .orange)
                TVScoreRow(label: "Draws", value: game.drawCount, color: .secondary)
            }
            .padding(20)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

            if game.winStreak > 1 {
                Label("\(game.winStreak) win streak 🔥", systemImage: "flame")
                    .font(.headline)
                    .foregroundStyle(.orange)
            }

            Spacer()

            VStack(spacing: 14) {
                Button("New Game", action: onNewGame)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)

                Button {
                    game.undoMove()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .disabled(!game.canUndo)

                Button("Options", action: onOptions)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct TVScoreRow: View {
    let label: String
    let value: Int
    let color: Color

    var body: some View {
        HStack {
            Text(label).foregroundStyle(color)
            Spacer()
            Text(value, format: .number)
                .contentTransition(.numericText())
        }
        .font(.title3.weight(.semibold))
    }
}

// MARK: - Options sheet (tvOS)
private struct TVOptionsView: View {
    @ObservedObject var difficultyManager: BotDifficultyManager
    let activeMode: MatchMode
    let onModeChange: (MatchMode) -> Void
    let onDifficultyChange: (Int) -> Void
    let onDismiss: () -> Void

    private let tiers = [(1, "Rookie"), (2, "Cadet"), (3, "Tactician"), (4, "Veteran"), (5, "Nemesis")]

    var body: some View {
        VStack(spacing: 40) {
            Text("Game Options")
                .font(.largeTitle.bold())

            HStack(spacing: 30) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Mode").font(.title2.weight(.semibold))
                    HStack(spacing: 16) {
                        TVOptionButton(label: "vs Bot",
                                       isSelected: activeMode == .bot) {
                            onModeChange(.bot)
                        }
                        TVOptionButton(label: "2 Players",
                                       isSelected: activeMode == .localPassAndPlay) {
                            onModeChange(.localPassAndPlay)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("Difficulty").font(.title2.weight(.semibold))
                    HStack(spacing: 16) {
                        ForEach(tiers, id: \.0) { level, name in
                            TVOptionButton(
                                label: name,
                                isSelected: difficultyManager.selectedLevel == level
                            ) {
                                onDifficultyChange(level)
                            }
                        }
                    }
                }
            }

            Button("Done", action: onDismiss)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(60)
    }
}

private struct TVOptionButton: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.headline)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(isSelected ? Color.accentColor.opacity(0.3) : Color.white.opacity(0.07),
                            in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
                )
                .scaleEffect(focused ? 1.05 : 1.0)
                .animation(.spring(response: 0.25), value: focused)
        }
        .buttonStyle(.plain)
        .focused($focused)
    }
}
#endif
