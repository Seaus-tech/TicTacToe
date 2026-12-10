#if os(tvOS)
import SwiftUI

struct TVContentView: View {
    @StateObject private var gameManager = OnlineGameManager()
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var botCandidateIndex: Int?
    @FocusState private var focusedCell: Int?
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true

    var body: some View {
        HStack(spacing: 64) {
            // Left: Large Focus-Reactive Liquid Glass Board
            VStack(spacing: 28) {
                HStack(spacing: 12) {
                    Image(systemName: game.isGameOver ? "flag.checkered" : (isBotThinking ? "sparkles" : "circle.fill"))
                        .foregroundStyle(game.isGameOver ? AnyShapeStyle(.secondary) : AnyShapeStyle(ApplePieceTheme.color(for: game.currentToken)))
                        .symbolEffect(.pulse, isActive: isBotThinking)

                    Text(game.resultMessage ?? game.turnOwnerLabel)
                        .font(.title2.weight(.semibold))
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: 3),
                    spacing: 20
                ) {
                    ForEach(0..<9) { index in
                        tvCell(for: index)
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
                .padding(24)
                .appleBoardGlass(
                    enabled: useLiquidGlass,
                    in: RoundedRectangle(cornerRadius: 36, style: .continuous)
                )
                .frame(width: 620, height: 620)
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

            // Right: Apple TV Score & Controls Panel
            VStack(alignment: .leading, spacing: 28) {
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

                VStack(alignment: .leading, spacing: 16) {
                    Picker("Mode", selection: $activeMode) {
                        Text("Play Bot").tag(MatchMode.bot)
                        Text("Two Players").tag(MatchMode.localPassAndPlay)
                    }
                    .pickerStyle(.segmented)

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
                            Text("Rookie").tag(1)
                            Text("Cadet").tag(2)
                            Text("Tactician").tag(3)
                            Text("Veteran").tag(4)
                            Text("Nemesis").tag(5)
                        }
                    }

                    Toggle("Liquid Glass", isOn: $useLiquidGlass)
                }

                HStack(spacing: 20) {
                    Button {
                        game.undoMove()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!game.canUndo)

                    Button("New Game", action: startFreshGame)
                        .buttonStyle(.borderedProminent)

                    if gameManager.isPlayerAuthenticated {
                        Button("Online", action: gameManager.presentMatchmakerInterface)
                    }
                }
            }
            .frame(width: 520)
        }
        .padding(60)
        .onAppear(perform: setupGame)
        .onChange(of: selectedGameMode) { _, newMode in
            game.activeGameMode = newMode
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

    private func tvCell(for index: Int) -> some View {
        let piece = game.board[index]
        let isWinning = game.winningLine?.contains(index) == true
        let isFocused = focusedCell == index
        let isConsidering = isBotThinking && botCandidateIndex == index
        let disabled = !piece.isEmpty || game.isGameOver || isBotThinking
        let cellShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        let tint: Color? = {
            if isWinning, !piece.isEmpty { return ApplePieceTheme.color(for: piece) }
            if isFocused, !disabled { return ApplePieceTheme.color(for: game.currentToken) }
            if isConsidering { return ApplePieceTheme.color(for: game.currentToken) }
            return nil
        }()

        return Button {
            game.humanTapped(index: index)
        } label: {
            ZStack {
                Color.clear
                    .appleBoardGlass(
                        enabled: useLiquidGlass,
                        in: cellShape,
                        tint: tint,
                        interactive: !disabled
                    )

                if !piece.isEmpty {
                    Image(systemName: piece == "X" ? "xmark" : "circle")
                        .font(.system(size: 74, weight: .heavy, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.gradient(for: piece))
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                } else if (isFocused && !disabled) || isConsidering {
                    Image(systemName: game.currentToken == "X" ? "xmark" : "circle")
                        .font(.system(size: 68, weight: .bold, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.color(for: game.currentToken).opacity(0.32))
                }
            }
            .rotationEffect(.degrees(isWinning ? -4 : ((isFocused && !disabled) || isConsidering ? -2.5 : 0)))
            .scaleEffect((isFocused && !disabled) || isConsidering ? 1.04 : 1.0)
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
        game.botLevel = difficultyManager.selectedLevel
        difficultyManager.fetchDifficulty()
        startFreshGame()
    }

    private func startFreshGame() {
        game.matchMode = activeMode
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame(keepPiece: true)
    }
}
#endif // os(tvOS)
