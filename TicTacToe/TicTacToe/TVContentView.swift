#if os(tvOS)
import SwiftUI

struct TVContentView: View {
    @StateObject private var gameManager = OnlineGameManager()
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var selectedBoardSize: BoardSize = .three
    @State private var botCandidateIndex: Int?
    @FocusState private var focusedCell: Int?
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true

    var body: some View {
        let n = selectedBoardSize.dimension
        let count = n * n
        let spacing: CGFloat = n <= 4 ? 18 : (n <= 8 ? 8 : 4)
        let trayPadding: CGFloat = n <= 4 ? 22 : 12

        HStack(spacing: 56) {
            VStack(spacing: 24) {
                HStack(spacing: 12) {
                    Image(systemName: game.isGameOver ? "flag.checkered" : (isBotThinking ? "sparkles" : "circle.fill"))
                        .foregroundStyle(game.isGameOver ? AnyShapeStyle(.secondary) : AnyShapeStyle(ApplePieceTheme.color(for: game.currentToken)))
                        .symbolEffect(.pulse, isActive: isBotThinking)

                    Text(game.resultMessage ?? game.turnOwnerLabel)
                        .font(.title2.weight(.semibold))

                    Text("•  " + selectedBoardSize.subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: n),
                    spacing: spacing
                ) {
                    ForEach(0..<count, id: \.self) { index in
                        tvCell(for: index, dimension: n)
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
                .padding(trayPadding)
                .appleBoardGlass(
                    enabled: useLiquidGlass,
                    in: RoundedRectangle(cornerRadius: n <= 5 ? 36 : 24, style: .continuous)
                )
                .frame(width: 680, height: 680)
                .task(id: isBotThinking) {
                    guard isBotThinking else {
                        botCandidateIndex = nil
                        return
                    }
                    while !Task.isCancelled {
                        let openCells = game.board.indices.filter { game.board[$0].isEmpty }
                        guard !openCells.isEmpty else { break }
                        let choices = openCells.filter { $0 != botCandidateIndex }
                        botCandidateIndex = (choices.isEmpty ? openCells : choices).randomElement()
                        try? await Task.sleep(for: .milliseconds(160))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 24) {
                Text("Tic Tac Toe")
                    .font(.largeTitle.weight(.bold))

                HStack(spacing: 0) {
                    tvScoreItem(title: "X", value: game.scoreX, color: ApplePieceTheme.xColor)
                    Divider().frame(height: 54)
                    tvScoreItem(title: "Draws", value: game.drawCount, color: .secondary)
                    Divider().frame(height: 54)
                    tvScoreItem(title: "O", value: game.scoreO, color: ApplePieceTheme.oColor)
                }
                .padding(.vertical, 16)
                .appleBoardGlass(
                    enabled: useLiquidGlass,
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                )

                VStack(alignment: .leading, spacing: 14) {
                    Picker("Mode", selection: $activeMode) {
                        Text("Play Bot").tag(MatchMode.bot)
                        Text("Two Players").tag(MatchMode.localPassAndPlay)
                    }
                    .pickerStyle(.segmented)

                    Picker("Grid Size", selection: $selectedBoardSize) {
                        ForEach(BoardSize.allCases) { size in
                            Text(size.subtitle).tag(size)
                        }
                    }

                    Picker("Rules", selection: $selectedGameMode) {
                        ForEach(GameMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    if activeMode == .bot {
                        Picker("Difficulty", selection: Binding(
                            get: { difficultyManager.selectedLevel },
                            set: { level in
                                difficultyManager.saveDifficultyToCloud(level: level)
                                game.botLevel = level
                                startFreshGame()
                            }
                        )) {
                            Text("Easy").tag(1)
                            Text("Normal").tag(2)
                            Text("Medium").tag(3)
                            Text("Hard").tag(4)
                            Text("Super Hard").tag(5)
                        }
                    }

                    Toggle("Liquid Glass", isOn: $useLiquidGlass)
                }

                HStack(spacing: 18) {
                    Button {
                        game.undoMove()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!game.canUndo)

                    Button("New Game", action: startFreshGame)
                        .buttonStyle(.borderedProminent)
                }

                HStack(spacing: 12) {
                    Image(systemName: "gamecontroller.fill")
                        .foregroundStyle(gameManager.isPlayerAuthenticated ? .green : .secondary)
                    Text(gameManager.isPlayerAuthenticated ? "Game Center Connected" : "Game Center Ready")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if gameManager.isPlayerAuthenticated {
                        Button("Online", action: gameManager.presentMatchmakerInterface)
                        Button(action: gameManager.presentLeaderboard) {
                            Label("Leaderboard", systemImage: "trophy.fill")
                        }
                    }
                }
            }
            .frame(width: 520)
        }
        .padding(50)
        .onAppear(perform: setupGame)
        .onChange(of: selectedGameMode) { _, newMode in
            game.activeGameMode = newMode
            startFreshGame()
        }
        .onChange(of: selectedBoardSize) { _, newSize in
            game.boardSize = newSize
            startFreshGame()
        }
        .onChange(of: activeMode) { _, newMode in
            game.matchMode = newMode
            startFreshGame()
        }
    }

    private var isBotThinking: Bool {
        !game.isGameOver && activeMode == .bot && game.currentToken == game.botPiece
    }

    private func tvScoreItem(title: String, value: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.headline)
                .foregroundStyle(color)
            Text(value, format: .number)
                .font(.title.weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    private func tvCell(for index: Int, dimension: Int) -> some View {
        let piece = game.board.indices.contains(index) ? game.board[index] : ""
        let isWinning = game.winningLine?.contains(index) == true
        let isFocused = focusedCell == index
        let isConsidering = isBotThinking && botCandidateIndex == index
        let disabled = !piece.isEmpty || game.isGameOver || isBotThinking
        let cellRadius: CGFloat = dimension <= 4 ? 22 : (dimension <= 8 ? 12 : 7)
        let cellShape = RoundedRectangle(cornerRadius: cellRadius, style: .continuous)
        let glyphSize: CGFloat = dimension == 3 ? 72 : (dimension == 4 ? 52 : (dimension == 5 ? 40 : (dimension == 8 ? 24 : 15)))

        let tint: Color? = {
            if isWinning, !piece.isEmpty { return ApplePieceTheme.color(for: piece) }
            if isFocused, !disabled { return ApplePieceTheme.color(for: game.currentToken) }
            if isConsidering { return ApplePieceTheme.color(for: game.currentToken) }
            return nil
        }()

        return Button {
            game.humanTapped(index)
        } label: {
            ZStack {
                Color.clear
                    .appleBoardGlass(
                        enabled: useLiquidGlass && dimension <= 8,
                        in: cellShape,
                        tint: tint,
                        interactive: !disabled && dimension <= 5
                    )

                if !piece.isEmpty {
                    Image(systemName: piece == "X" ? "xmark" : "circle")
                        .font(.system(size: glyphSize, weight: .heavy, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.gradient(for: piece))
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                } else if (isFocused && !disabled) || isConsidering {
                    Image(systemName: game.currentToken == "X" ? "xmark" : "circle")
                        .font(.system(size: glyphSize * 0.9, weight: .bold, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.color(for: game.currentToken).opacity(0.32))
}
}
.rotationEffect(.degrees(isWinning ? -4 : (((isFocused && !disabled) || isConsidering) && dimension <= 5 ? -2.5 : 0)))
.scaleEffect(((isFocused && !disabled) || isConsidering) && dimension <= 5 ? 1.04 : 1.0)
.animation(.spring(response: 0.28, dampingFraction: 0.72), value: piece)
.animation(.easeOut(duration: 0.16), value: isFocused)
.animation(.easeInOut(duration: 0.14), value: isConsidering)
}
.buttonStyle(.card)
.focused($focusedCell, equals: index)
.disabled(disabled)
}
private func setupGame() {
game.onlineManager = gameManager
game.matchMode = activeMode
game.activeGameMode = selectedGameMode
game.boardSize = selectedBoardSize
game.botLevel = difficultyManager.selectedLevel
difficultyManager.fetchDifficulty()
startFreshGame()
}
private func startFreshGame() {
game.matchMode = activeMode
game.boardSize = selectedBoardSize
game.botLevel = difficultyManager.selectedLevel
game.startNewGame(keepPiece: true)
}
}
#endif // os(tvOS)
