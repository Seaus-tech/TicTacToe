#if os(visionOS)
import SwiftUI

struct VisionContentView: View {
    @StateObject private var gameManager = OnlineGameManager()
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var selectedBoardSize: BoardSize = .three
    @State private var botCandidateIndex: Int?
    @State private var showOptions = false
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true

    var body: some View {
        let n = selectedBoardSize.dimension
        let count = n * n
        let spacing: CGFloat = n <= 4 ? 16 : (n <= 8 ? 7 : 3.5)
        let trayPadding: CGFloat = n <= 4 ? 20 : 12
        let boardSide: CGFloat = n >= 8 ? 560 : 460

        VStack(spacing: 24) {
            HStack(spacing: 0) {
                visionScoreItem(title: "X", value: game.scoreX, color: ApplePieceTheme.xColor)
                Divider().frame(height: 40)
                visionScoreItem(title: "Draws", value: game.drawCount, color: .secondary)
                Divider().frame(height: 40)
                visionScoreItem(title: "O", value: game.scoreO, color: ApplePieceTheme.oColor)
            }
            .frame(maxWidth: 400)
            .padding(.vertical, 12)
            .appleBoardGlass(
                enabled: useLiquidGlass,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )

            VStack(spacing: 4) {
                Label {
                    Text(game.resultMessage ?? game.turnOwnerLabel)
                        .font(.title3.weight(.semibold))
                } icon: {
                    Image(systemName: game.isGameOver ? "flag.checkered" : (isBotThinking ? "sparkles" : "circle.fill"))
                        .foregroundStyle(game.isGameOver ? AnyShapeStyle(.secondary) : AnyShapeStyle(ApplePieceTheme.color(for: game.currentToken)))
                        .symbolEffect(.pulse, isActive: isBotThinking)
                }

                Text(selectedBoardSize.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: n),
                spacing: spacing
            ) {
                ForEach(0..<count, id: \.self) { index in
                    visionCell(for: index, dimension: n)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .padding(trayPadding)
            .appleBoardGlass(
                enabled: useLiquidGlass,
                in: RoundedRectangle(cornerRadius: n <= 5 ? 32 : 20, style: .continuous)
            )
            .frame(width: boardSide, height: boardSide)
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
        .padding(32)
        .ornament(attachmentAnchor: .scene(.bottom)) {
            HStack(spacing: 16) {
                Button {
                    game.undoMove()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .disabled(!game.canUndo)

                Button("New Game", action: startFreshGame)
                    .buttonStyle(.borderedProminent)

                Button {
                    showOptions.toggle()
                } label: {
                    Label("Options", systemImage: "slider.horizontal.3")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassBackgroundEffect()
        }
        .popover(isPresented: $showOptions) {
            Form {
                Section("Mode") {
                    Picker("Players", selection: $activeMode) {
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
                }

                Section("Appearance") {
                    Toggle("Liquid Glass", isOn: $useLiquidGlass)
                }

                if gameManager.isPlayerAuthenticated {
                    Section("Online") {
                        Button("Play Online", action: gameManager.presentMatchmakerInterface)
                        Button("Leaderboard", action: gameManager.presentLeaderboard)
                    }
                }
            }
            .frame(width: 380, height: 460)
        }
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

    private func visionScoreItem(title: String, value: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(color)
            Text(value, format: .number)
                .font(.title2.weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    private func visionCell(for index: Int, dimension: Int) -> some View {
        let piece = game.board.indices.contains(index) ? game.board[index] : ""
        let isWinning = game.winningLine?.contains(index) == true
        let isConsidering = isBotThinking && botCandidateIndex == index
        let disabled = !piece.isEmpty || game.isGameOver || isBotThinking
        let cellRadius: CGFloat = dimension <= 4 ? 22 : (dimension <= 8 ? 11 : 6)
        let cellShape = RoundedRectangle(cornerRadius: cellRadius, style: .continuous)
        let glyphSize: CGFloat = dimension == 3 ? 54 : (dimension == 4 ? 38 : (dimension == 5 ? 28 : (dimension == 8 ? 18 : 12)))

        let tint: Color? = {
            if isWinning, !piece.isEmpty { return ApplePieceTheme.color(for: piece) }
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
                        .offset(z: isWinning ? 18 : 8)
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                } else if isConsidering {
                    Image(systemName: game.currentToken == "X" ? "xmark" : "circle")
                        .font(.system(size: glyphSize * 0.9, weight: .bold, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.color(for: game.currentToken).opacity(0.32))
                }
            }
            .rotationEffect(.degrees(isWinning ? -4 : (isConsidering && dimension <= 5 ? -2.5 : 0)))
            .hoverEffect()
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: piece)
            .animation(.easeInOut(duration: 0.14), value: isConsidering)
        }
.buttonStyle(.plain)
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
#endif // os(visionOS)
