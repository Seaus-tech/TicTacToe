#if os(visionOS)
import SwiftUI

struct VisionContentView: View {
    @StateObject private var gameManager = OnlineGameManager()
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var botCandidateIndex: Int?
    @State private var showOptions = false
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true

    var body: some View {
        VStack(spacing: 28) {
            // Spatial Glass Scoreboard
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

            // Turn / Bot Thinking Status
            Label {
                Text(game.resultMessage ?? game.turnOwnerLabel)
                    .font(.title3.weight(.semibold))
            } icon: {
                Image(systemName: game.isGameOver ? "flag.checkered" : (isBotThinking ? "sparkles" : "circle.fill"))
                    .foregroundStyle(game.isGameOver ? AnyShapeStyle(.secondary) : AnyShapeStyle(ApplePieceTheme.color(for: game.currentToken)))
                    .symbolEffect(.pulse, isActive: isBotThinking)
            }

            // Spatial 3x3 Glass Board
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3),
                spacing: 16
            ) {
                ForEach(0..<9) { index in
                    visionCell(for: index)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .padding(20)
            .appleBoardGlass(
                enabled: useLiquidGlass,
                in: RoundedRectangle(cornerRadius: 32, style: .continuous)
            )
            .frame(width: 460, height: 460)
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
        .padding(36)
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
            .frame(width: 360, height: 420)
        }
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

    private func visionCell(for index: Int) -> some View {
        let piece = game.board[index]
        let isWinning = game.winningLine?.contains(index) == true
        let isConsidering = isBotThinking && botCandidateIndex == index
        let disabled = !piece.isEmpty || game.isGameOver || isBotThinking
        let cellShape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        let tint: Color? = {
            if isWinning, !piece.isEmpty { return ApplePieceTheme.color(for: piece) }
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
                        .font(.system(size: 54, weight: .heavy, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.gradient(for: piece))
                        .offset(z: isWinning ? 18 : 8)
                        .transition(.scale(scale: 0.72).combined(with: .opacity))
                } else if isConsidering {
                    Image(systemName: game.currentToken == "X" ? "xmark" : "circle")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundStyle(ApplePieceTheme.color(for: game.currentToken).opacity(0.32))
                }
            }
            .rotationEffect(.degrees(isWinning ? -4 : (isConsidering ? -2.5 : 0)))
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
#endif // os(visionOS)
