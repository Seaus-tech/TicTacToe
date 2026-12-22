import SwiftUI
import GameKit

// ============================================================================
// MARK: - 1. Shared NEO-GRID Studio sections (iOS, iPadOS, macOS, tvOS, visionOS)
//         watchOS keeps its own compact TabView implementation further below.
// ============================================================================
#if !os(watchOS)

enum AppSection: Hashable {
    case play
    case ultimate
    case dailyPuzzle
    case campaign
    case tournament
    case options
    case score
}

// ----------------------------------------------------------------------------
// iOS, iPadOS & macOS root (NavigationSplitView based)
// ----------------------------------------------------------------------------
#if os(iOS) || os(macOS)

struct ContentView: View {
    @EnvironmentObject private var gameManager: OnlineGameManager
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var selectedBoardSize: BoardSize = .three
    @State private var selectedSection: AppSection? = .play
    @State private var showWhatsNew = false
    @State private var showHowToPlay = false
    @State private var showTutorial = false
    @State private var showPiecePicker = false

    @AppStorage("appAppearance") private var appearance = 0
    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false
    @AppStorage("selectedPieceSkin") private var selectedPieceSkinRaw = PieceSkin.classic.rawValue
    @AppStorage("selectedNeonPalette") private var selectedNeonPaletteRaw = NeonPalette.crimsonCobalt.rawValue

    private var activeSkin: PieceSkin {
        PieceSkin(rawValue: selectedPieceSkinRaw) ?? .classic
    }

    private var activePalette: NeonPalette {
        NeonPalette(rawValue: selectedNeonPaletteRaw) ?? .crimsonCobalt
    }

    var body: some View {
        NavigationSplitView {
            GameSidebar(
                selection: $selectedSection,
                scoreX: game.scoreX,
                scoreO: game.scoreO,
                drawCount: game.drawCount,
                palette: activePalette
            )
            .navigationSplitViewColumnWidth(min: 205, ideal: 235, max: 290)
        } detail: {
            ZStack {
                NeoGridAmbientBackground(activeToken: game.currentToken, palette: activePalette)
                    .ignoresSafeArea()

                detailContent
            }
            .navigationTitle(title(for: selectedSection ?? .play))
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if selectedSection == .play {
                        Button {
                            showTutorial = true
                        } label: {
                            Label("Tutorial", systemImage: "graduationcap")
                        }

                        Button(action: newGameRequested) {
                            Label("New Game", systemImage: "plus")
                        }
                        .keyboardShortcut("n", modifiers: .command)
                    }

                    Menu {
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag(0)
                            Text("Light").tag(1)
                            Text("Dark").tag(2)
                        }
                        Divider()
                        Button("Interactive Tutorial") { showTutorial = true }
                        Button("How to Play") { showHowToPlay = true }
                        Button("What’s New") { showWhatsNew = true }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(.accentColor)
        .preferredColorScheme(preferredColorScheme)
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewView(isPresented: $showWhatsNew)
                .preferredColorScheme(preferredColorScheme)
        }
        .sheet(isPresented: $showHowToPlay, onDismiss: { hasSeenHowToPlay = true }) {
            HowToPlayView(isPresented: $showHowToPlay)
                .preferredColorScheme(preferredColorScheme)
        }
        .sheet(isPresented: $showTutorial) {
            TutorialView(
                isPresented: $showTutorial,
                difficulty: Binding(
                    get: { difficultyManager.selectedLevel },
                    set: { level in
                        difficultyManager.saveDifficultyToCloud(level: level)
                        game.botLevel = level
                    }
                ),
                onStartGuidedBotGame: { chosenLevel in
                    startGuidedBotTutorial(level: chosenLevel)
                }
            )
            .preferredColorScheme(preferredColorScheme)
        }
        .sheet(isPresented: $showPiecePicker) {
            PiecePickerSheet(humanPiece: $game.humanPiece) {
                showPiecePicker = false
                startFreshGame()
            }
            .preferredColorScheme(preferredColorScheme)
        }
        .sheet(isPresented: $gameManager.showFirstTurnVote) {
            FirstTurnVoteSheet(
                opponentName: gameManager.opponentName,
                localVote: gameManager.localVote,
                remoteVote: gameManager.remoteVote,
                resolvedDecision: gameManager.resolvedFirstTurn,
                onVote: { vote in
                    gameManager.submitFirstTurnVote(vote)
                }
            )
            .preferredColorScheme(preferredColorScheme)
        }
        .alert("Opponent Disconnected", isPresented: $game.opponentDisconnected) {
            Button("OK", action: endOnlineMatch)
        } message: {
            Text("Your opponent left the game.")
        }
        .onAppear(perform: setupGame)
        .onChange(of: selectedGameMode) { _, newMode in
            game.activeGameMode = newMode
            startFreshGame()
            if activeMode == .online {
                gameManager.sendBoardConfig(boardSizeRaw: selectedBoardSize.dimension, gameModeRaw: newMode.rawValue)
            }
        }
        .onChange(of: selectedBoardSize) { _, newSize in
            game.boardSize = newSize
            startFreshGame()
            if activeMode == .online {
                gameManager.sendBoardConfig(boardSizeRaw: newSize.dimension, gameModeRaw: selectedGameMode.rawValue)
            }
        }
        .onChange(of: activeMode) { _, newMode in
            guard gameManager.currentMatch == nil else { return }
            game.matchMode = newMode
            game.activeBossID = nil

            if newMode == .bot {
                showPiecePicker = true
            } else {
                game.isTutorialMode = false
                game.humanPiece = "X"
                startFreshGame()
            }
        }
        .onChange(of: gameManager.currentMatch == nil) { _, isNil in
            if !isNil {
                selectedSection = .play
                activeMode = .online
                game.matchMode = .online
                game.isTutorialMode = false
                game.activeBossID = nil
                if let isFirst = gameManager.pendingIsFirst {
                    activateOnlineSession(isFirst: isFirst)
                }
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selectedSection ?? .play {
        case .play:
            GameView(
                game: game,
                activeMode: $activeMode,
                selectedBoardSize: $selectedBoardSize,
                selectedGameMode: $selectedGameMode,
                opponentName: gameManager.opponentName,
                skin: activeSkin,
                palette: activePalette,
                onNewGame: newGameRequested,
                onOnlinePlay: gameManager.presentMatchmakerInterface
            )
        case .ultimate:
            UltimateTicTacToeView()
        case .dailyPuzzle:
            DailyPuzzleView()
        case .campaign:
            BossCampaignView { boss in
                launchBossBattle(boss)
            }
        case .tournament:
            TournamentBracketView()
        case .options:
            GameOptionsView(
                game: game,
                activeMode: $activeMode,
                selectedGameMode: $selectedGameMode,
                selectedBoardSize: $selectedBoardSize,
                difficulty: Binding(
                    get: { difficultyManager.selectedLevel },
                    set: setDifficulty
                ),
                selectedSkinRaw: $selectedPieceSkinRaw,
                selectedPaletteRaw: $selectedNeonPaletteRaw,
                onlineAvailable: gameManager.isPlayerAuthenticated,
                onOnlinePlay: gameManager.presentMatchmakerInterface,
                onOpenTutorial: { showTutorial = true }
            )
        case .score:
            ScoreView(
                scoreX: game.scoreX,
                scoreO: game.scoreO,
                draws: game.drawCount,
                winStreak: game.winStreak,
                palette: activePalette,
                isGameCenterAvailable: gameManager.isPlayerAuthenticated,
                onShowLeaderboard: gameManager.presentLeaderboard,
                onReset: game.resetScores
            )
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearance {
        case 1: .light
        case 2: .dark
        default: nil
        }
    }

    // MARK: - Helpers & Actions

    private func title(for section: AppSection) -> String {
        switch section {
        case .play: "NEO-GRID"
        case .ultimate: "Ultimate"
        case .dailyPuzzle: "Daily Puzzle"
        case .campaign: "Boss Campaign"
        case .tournament: "Tournament"
        case .options: "Options"
        case .score: "Scoreboard"
        }
    }

    private func setDifficulty(_ level: Int) {
        difficultyManager.saveDifficultyToCloud(level: level)
        game.botLevel = level
        if activeMode == .bot {
            startFreshGame()
        }
    }

    private func launchBossBattle(_ boss: GridBoss) {
        selectedSection = .play
        activeMode = .bot
        selectedBoardSize = boss.boardSize
        selectedGameMode = boss.gameMode
        game.matchMode = .bot
        game.boardSize = boss.boardSize
        game.activeGameMode = boss.gameMode
        game.botLevel = boss.botLevel
        game.activeBossID = boss.id
        game.isTutorialMode = false
        game.humanPiece = "X"
        game.startNewGame(keepPiece: true)
    }

    private func startGuidedBotTutorial(level: Int) {
        difficultyManager.saveDifficultyToCloud(level: level)
        selectedSection = .play
        activeMode = .bot
        game.matchMode = .bot
        game.botLevel = level
        game.isTutorialMode = true
        game.humanPiece = "X"
        game.startNewGame(keepPiece: true)
    }

    private func newGameRequested() {
        if activeMode == .online {
            game.startNewGame(keepPiece: true)
            gameManager.requestNewVoteSession()
        } else if activeMode == .bot {
            showPiecePicker = true
        } else {
            startFreshGame()
        }
    }

    private func setupGame() {
        game.onlineManager = gameManager
        game.matchMode = activeMode
        game.activeGameMode = selectedGameMode
        game.boardSize = selectedBoardSize
        game.botLevel = difficultyManager.selectedLevel
        difficultyManager.fetchDifficulty()
        setupOnlineMoveListener()
        game.updatePrediction()

        if gameManager.currentMatch != nil {
            selectedSection = .play
            activeMode = .online
            game.matchMode = .online
            game.isTutorialMode = false
            if let isFirst = gameManager.pendingIsFirst {
                activateOnlineSession(isFirst: isFirst)
            }
        }

        if !hasSeenHowToPlay {
            showHowToPlay = true
            if lastTrackedVersion.isEmpty,
               let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                lastTrackedVersion = version
            }
        } else if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                  lastTrackedVersion != version {
            showWhatsNew = true
            lastTrackedVersion = version
        }
    }

    private func activateOnlineSession(isFirst: Bool) {
        selectedSection = .play
        activeMode = .online
        game.matchMode = .online
        game.isTutorialMode = false
        game.humanPiece = isFirst ? "X" : "O"
        game.currentToken = "X"
        game.startNewGame(keepPiece: true)
    }

    private func setupOnlineMoveListener() {
        gameManager.onMoveReceived = { index in
            game.receiveOnlineMove(index: index)
        }
        gameManager.onOpponentDisconnected = {
            game.opponentDisconnected = true
        }
        gameManager.onMatchStarted = { isFirst in
            activateOnlineSession(isFirst: isFirst)
        }
        gameManager.onResetReceived = {
            game.startNewGame(keepPiece: true)
        }
        gameManager.onBoardConfigReceived = { sizeRaw, modeRaw in
            if let size = BoardSize.allCases.first(where: { $0.dimension == sizeRaw }) {
                selectedBoardSize = size
                game.boardSize = size
            }
            if let mode = GameMode(rawValue: modeRaw) {
                selectedGameMode = mode
                game.activeGameMode = mode
            }
            game.startNewGame(keepPiece: true)
        }
    }

    private func startFreshGame() {
        game.matchMode = activeMode
        game.boardSize = selectedBoardSize
        game.activeGameMode = selectedGameMode
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame(keepPiece: true)
    }

    private func endOnlineMatch() {
        gameManager.currentMatch?.disconnect()
        gameManager.currentMatch = nil
        gameManager.pendingIsFirst = nil
        activeMode = .bot
        game.matchMode = .bot
        game.opponentDisconnected = false
        startFreshGame()
    }
}

private struct GameSidebar: View {
    @Binding var selection: AppSection?
    let scoreX: Int
    let scoreO: Int
    let drawCount: Int
    let palette: NeonPalette

    var body: some View {
        List(selection: $selection) {
            Section("Arenas") {
                Label("Classic & Mega", systemImage: "gamecontroller.fill")
                    .tag(AppSection.play)
                Label("Ultimate 9×9", systemImage: "square.grid.3x3.square")
                    .tag(AppSection.ultimate)
                Label("Daily Puzzle", systemImage: "calendar.badge.clock")
                    .tag(AppSection.dailyPuzzle)
                Label("Boss Campaign", systemImage: "crown.fill")
                    .tag(AppSection.campaign)
                Label("Tournament", systemImage: "person.3.sequence.fill")
                    .tag(AppSection.tournament)
            }
            Section("Studio") {
                Label("Game Options", systemImage: "slider.horizontal.3")
                    .tag(AppSection.options)
                Label("Score & Ranks", systemImage: "trophy.fill")
                    .tag(AppSection.score)
            }
            Section("Session Standings") {
                LabeledContent {
                    Text(scoreX, format: .number)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .foregroundStyle(palette.xColor)
                } label: {
                    Label("Player X", systemImage: "xmark")
                        .foregroundStyle(palette.xColor)
                }
                LabeledContent {
                    Text(scoreO, format: .number)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .foregroundStyle(palette.oColor)
                } label: {
                    Label("Player O", systemImage: "circle")
                        .foregroundStyle(palette.oColor)
                }
                LabeledContent {
                    Text(drawCount, format: .number)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                } label: {
                    Label("Draws", systemImage: "equal")
                }
            }
        }
        .navigationTitle("NEO-GRID")
        .listStyle(.sidebar)
    }
}
#endif // os(iOS) || os(macOS)

// ----------------------------------------------------------------------------
// Shared ambient background (all non-watch platforms)
// ----------------------------------------------------------------------------
private struct NeoGridAmbientBackground: View {
    let activeToken: String
    let palette: NeonPalette
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let baseOpacity = colorScheme == .dark ? 0.22 : 0.11
        let activeBoost = colorScheme == .dark ? 0.30 : 0.16
        ZStack {
            Color.clear
            RadialGradient(
                colors: [
                    palette.xColor.opacity(activeToken == "X" ? activeBoost : baseOpacity),
                    .clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 460
            )
            RadialGradient(
                colors: [
                    palette.oColor.opacity(activeToken == "O" ? activeBoost : baseOpacity),
                    .clear
                ],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 460
            )
        }
        .animation(.easeInOut(duration: 0.45), value: activeToken)
    }
}

// ----------------------------------------------------------------------------
// Shared live arena view (Classic & Mega play with all Wave 1-3 features)
// ----------------------------------------------------------------------------
private struct GameView: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    @Binding var activeMode: MatchMode
    @Binding var selectedBoardSize: BoardSize
    @Binding var selectedGameMode: GameMode
    let opponentName: String
    let skin: PieceSkin
    let palette: NeonPalette
    let onNewGame: () -> Void
    let onOnlinePlay: () -> Void

    @State private var replayStep: Int?
    @State private var botCandidateIndex: Int?

    init(
        game: GameViewModel,
        activeMode: Binding<MatchMode>,
        selectedBoardSize: Binding<BoardSize>,
        selectedGameMode: Binding<GameMode>,
        opponentName: String,
        skin: PieceSkin,
        palette: NeonPalette,
        onNewGame: @escaping () -> Void,
        onOnlinePlay: @escaping () -> Void
    ) {
        self.game = game
        self.blitzClock = game.blitzClock
        self._activeMode = activeMode
        self._selectedBoardSize = selectedBoardSize
        self._selectedGameMode = selectedGameMode
        self.opponentName = opponentName
        self.skin = skin
        self.palette = palette
        self.onNewGame = onNewGame
        self.onOnlinePlay = onOnlinePlay
    }

    static func maxBoardSide(forDimension dimension: Int) -> CGFloat {
        #if os(tvOS)
        // Apple TV has a 1920pt canvas — give the arena the room it deserves.
        return dimension >= 8 ? 1000 : 780
        #elseif os(visionOS)
        return dimension >= 8 ? 620 : 480
        #else
        return dimension >= 8 ? 500 : 390
        #endif
    }

    private var displayedBoard: [String] {
        guard let replayStep,
              game.replayBoards.indices.contains(replayStep) else {
            return game.board
        }
        return game.replayBoards[replayStep]
    }

    var body: some View {
        let isReviewing = replayStep != nil
        let moveCount = max(game.replayBoards.count - 1, 0)
        let isBotThinking = !isReviewing && !game.isGameOver && activeMode == .bot && game.currentToken == game.botPiece
        let maxBoardSide = Self.maxBoardSide(forDimension: game.boardSize.dimension)
        let opponentPiece = game.humanPiece == "X" ? "O" : "X"
        let tutorialMove = isReviewing ? nil : game.prediction.bestMove
        let visibleSet: Set<Int>? = (game.isFogOfWar && !game.isGameOver && !isReviewing)
            ? ChaosArenaState.visibleIndices(board: displayedBoard, dimension: game.boardSize.dimension, viewerToken: game.humanPiece)
            : nil

        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                quickControlBar

                if blitzClock.isEnabled && !game.isGameOver {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                            .foregroundStyle(blitzClock.remainingSeconds <= 3 ? .red : .orange)
                        Text("BLITZ CLOCK: " + String(blitzClock.remainingSeconds) + "s")
                    }
                    .font(.caption.weight(.heavy))
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .liquidGlassStyle(cornerRadius: 999)
                }

                if activeMode == .online {
                    HStack(spacing: 6) {
                        Image(systemName: "person.2.fill")
                            .foregroundStyle(.green)
                        Text("YOU (" + game.humanPiece + ") VS. " + opponentName.uppercased() + " (" + opponentPiece + ")")
                    }
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .liquidGlassStyle(cornerRadius: 999)
                } else if game.isTutorialMode && activeMode == .bot {
                    HStack(spacing: 8) {
                        Image(systemName: "graduationcap.fill")
                            .foregroundStyle(.green)
                        Text("TUTORIAL COACH ACTIVE")
                        Button("Exit") {
                            game.isTutorialMode = false
                            game.updatePrediction()
                        }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(.bold))
                    }
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .liquidGlassStyle(cornerRadius: 999)
                }

                ScoreSummary(
                    scoreX: game.scoreX,
                    scoreO: game.scoreO,
                    draws: game.drawCount,
                    activeToken: game.isGameOver ? nil : game.currentToken,
                    skin: skin,
                    palette: palette
                )

                GameStatus(
                    text: replayStep == nil ? (game.resultMessage ?? game.turnOwnerLabel) : "Reviewing game",
                    subtitle: game.boardSize.subtitle + " • " + game.activeGameMode.rawValue,
                    isComplete: game.isGameOver,
                    isThinking: isBotThinking,
                    token: game.currentToken,
                    palette: palette
                )

                if game.isChaosMode && !game.isGameOver && !isReviewing {
                    chaosPowerUpBar
                }

                if !isReviewing, let tieHint = game.prediction.tieHintMessage {
                    TiePredictionBanner(message: tieHint)
                        .frame(maxWidth: 420)
                }

                if let tutorialMove {
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(.yellow)
                        Text(tutorialMove.reason)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .liquidGlassStyle(cornerRadius: 14)
                    .frame(maxWidth: 420)
                }

                BoardView(
                    board: displayedBoard,
                    boardSize: game.boardSize,
                    currentToken: game.currentToken,
                    botCandidateIndex: isBotThinking ? botCandidateIndex : nil,
                    recommendedIndex: tutorialMove?.bestIndex,
                    winningLine: isReviewing ? nil : game.winningLine,
                    shieldedCells: game.chaosState.shieldedCells,
                    visibleCells: visibleSet,
                    isGravityDrop: game.activeGameMode == .gravityDrop,
                    lastPlacedIndex: isReviewing ? nil : game.lastPlacedIndex,
                    lastDropRows: game.lastDropRows,
                    moveAnimationID: game.moveAnimationID,
                    isGameOver: game.isGameOver || isReviewing,
                    isBotTurn: isReviewing || (activeMode == .bot && game.currentToken == game.botPiece),
                    isOnlineOpponentTurn: isReviewing || (activeMode == .online && game.currentToken != game.humanPiece),
                    skin: skin,
                    palette: palette,
                    selectCell: game.humanTapped
                )
                .frame(maxWidth: maxBoardSide, maxHeight: maxBoardSide)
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

                if let replayStep {
                    replayControls(step: replayStep, moveCount: moveCount)
                        .frame(maxWidth: 420)
                } else {
                    actionControls
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: game.replayBoards.count) { _, count in
            if count == 0 {
                replayStep = nil
            }
        }
    }

    private var chaosPowerUpBar: some View {
        let energy = game.chaosState.energy(for: game.currentToken)
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Label("CHAOS ENERGY: " + String(energy) + "/6", systemImage: "bolt.fill")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.yellow)
                ForEach(ChaosPowerUp.allCases) { powerUp in
                    let isArmed = game.chaosState.armedPowerUp == powerUp
                    let canAfford = energy >= powerUp.cost
                    Button {
                        game.armPowerUp(powerUp)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: powerUp.symbol)
                            Text(powerUp.rawValue + " (" + String(powerUp.cost) + ")")
                        }
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isArmed ? Color.yellow.opacity(0.30) : Color.primary.opacity(0.08), in: Capsule())
                        .overlay(Capsule().strokeBorder(isArmed ? Color.yellow : Color.clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAfford)
                }
            }
            if let armed = game.chaosState.armedPowerUp {
                Text("Tap a tile to unleash " + armed.rawValue + ": " + armed.description)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlassStyle(cornerRadius: 16)
    }

    private var quickControlBar: some View {
        let gridText = String(selectedBoardSize.dimension) + "×" + String(selectedBoardSize.dimension)
        return HStack(spacing: 10) {
            if activeMode != .online {
                Menu {
                    Button {
                        activeMode = .bot
                    } label: {
                        Label("Play Bot", systemImage: activeMode == .bot ? "checkmark" : "cpu")
                    }
                    Button {
                        activeMode = .localPassAndPlay
                    } label: {
                        Label("Two Players", systemImage: activeMode == .localPassAndPlay ? "checkmark" : "person.2")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: activeMode == .bot ? "cpu" : "person.2")
                        Text(activeMode == .bot ? "Bot" : "2P")
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .liquidGlassStyle(cornerRadius: 999)
                }
                .buttonStyle(.plain)
            }
            Menu {
                ForEach(BoardSize.allCases) { size in
                    Button {
                        selectedBoardSize = size
                    } label: {
                        if selectedBoardSize == size {
                            Label(size.subtitle, systemImage: "checkmark")
                        } else {
                            Text(size.subtitle)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.grid.3x3")
                    Text(gridText)
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .liquidGlassStyle(cornerRadius: 999)
            }
            .buttonStyle(.plain)
            Menu {
                ForEach(GameMode.allCases) { mode in
                    Button {
                        selectedGameMode = mode
                    } label: {
                        if selectedGameMode == mode {
                            Label(mode.rawValue, systemImage: "checkmark")
                        } else {
                            Text(mode.rawValue)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                    Text(selectedGameMode.rawValue)
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .liquidGlassStyle(cornerRadius: 999)
            }
            .buttonStyle(.plain)
        }
    }

    private func replayControls(step: Int, moveCount: Int) -> some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    replayStep = max(0, step - 1)
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .disabled(step == 0)

                Spacer()

                Text("Move " + String(step) + " of " + String(moveCount))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()

                Spacer()

                Button {
                    replayStep = min(moveCount, step + 1)
                } label: {
                    Label("Next", systemImage: "chevron.right")
                }
                .disabled(step == moveCount)
            }
            #if !os(tvOS)
            // Slider has no tvOS counterpart — Previous/Next cover replay there.
            Slider(
                value: Binding(
                    get: { Double(replayStep ?? 0) },
                    set: { replayStep = Int($0.rounded()) }
                ),
                in: 0...Double(max(moveCount, 1)),
                step: 1
            )
            .disabled(moveCount == 0)
            #endif
            Button("Done Reviewing") {
                replayStep = nil
            }
            .liquidGlassButtonStyle(isProminent: true)
        }
        .padding(16)
        .liquidGlassStyle(cornerRadius: 20)
    }

    private var actionControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    game.undoMove()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .frame(minWidth: 110)
                }
                .liquidGlassButtonStyle(isProminent: false)
                .disabled(!game.canUndo)

                Button(action: onNewGame) {
                    Label("New Game", systemImage: "arrow.clockwise")
                        .frame(minWidth: 130)
                }
                .liquidGlassButtonStyle(isProminent: true)
            }
            HStack(spacing: 12) {
                Button(action: onOnlinePlay) {
                    Label("Play Online", systemImage: "antenna.radiowaves.left.and.right")
                }
                .liquidGlassButtonStyle(isProminent: false)

                if game.isGameOver && !game.replayBoards.isEmpty {
                    Button {
                        replayStep = 0
                    } label: {
                        Label("Review", systemImage: "backward.end")
                    }
                    .liquidGlassButtonStyle(isProminent: false)
                }
            }
            .controlSize(.large)
        }
    }
}

private struct ScoreSummary: View {
    let scoreX: Int
    let scoreO: Int
    let draws: Int
    let activeToken: String?
    let skin: PieceSkin
    let palette: NeonPalette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        HStack(spacing: 8) {
            ScoreBadge(
                title: "PLAYER X",
                symbol: skin.xSymbol,
                value: scoreX,
                color: palette.xColor,
                isActive: activeToken == "X"
            )
            ScoreBadge(
                title: "DRAWS",
                symbol: "equal",
                value: draws,
                color: .secondary,
                isActive: false
            )
            ScoreBadge(
                title: "PLAYER O",
                symbol: skin.oSymbol,
                value: scoreO,
                color: palette.oColor,
                isActive: activeToken == "O"
            )
        }
        .frame(maxWidth: 400)
        .padding(8)
        .appleBoardGlass(in: shape)
    }
}

private struct ScoreBadge: View {
    let title: String
    let symbol: String
    let value: Int
    let color: Color
    let isActive: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.caption2.weight(.heavy))
                Text(title)
                    .font(.caption2.weight(.heavy))
            }
            .foregroundStyle(color)
            Text(value, format: .number)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isActive ? color.opacity(0.14) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isActive ? color.opacity(0.45) : Color.clear, lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.25), value: isActive)
    }
}

private struct GameStatus: View {
    let text: String
    let subtitle: String
    let isComplete: Bool
    let isThinking: Bool
    let token: String
    let palette: NeonPalette

    var body: some View {
        let tokenColor = token == "X" ? palette.xColor : palette.oColor
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: isComplete ? "flag.checkered" : (isThinking ? "sparkles" : (token == "X" ? "xmark.circle.fill" : "circle.inset.filled")))
                    .foregroundStyle(isComplete ? AnyShapeStyle(.primary) : AnyShapeStyle(tokenColor))
                    .symbolEffect(.pulse, isActive: isThinking)
                Text(text)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .liquidGlassStyle(cornerRadius: 999)

            Text(subtitle)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .animation(.default, value: text)
    }
}

// ----------------------------------------------------------------------------
// Shared NEO-GRID Game Options & Score Views
// ----------------------------------------------------------------------------
private struct GameOptionsView: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    @ObservedObject var soundManager = SoundAndHaptics.shared
    @Binding var activeMode: MatchMode
    @Binding var selectedGameMode: GameMode
    @Binding var selectedBoardSize: BoardSize
    @Binding var difficulty: Int
    @Binding var selectedSkinRaw: String
    @Binding var selectedPaletteRaw: String
    let onlineAvailable: Bool
    let onOnlinePlay: () -> Void
    let onOpenTutorial: () -> Void

    @AppStorage("liquidGlassMode") private var liquidGlassModeRaw = LiquidGlassMode.apple.rawValue

    init(
        game: GameViewModel,
        activeMode: Binding<MatchMode>,
        selectedGameMode: Binding<GameMode>,
        selectedBoardSize: Binding<BoardSize>,
        difficulty: Binding<Int>,
        selectedSkinRaw: Binding<String>,
        selectedPaletteRaw: Binding<String>,
        onlineAvailable: Bool,
        onOnlinePlay: @escaping () -> Void,
        onOpenTutorial: @escaping () -> Void
    ) {
        self.game = game
        self.blitzClock = game.blitzClock
        self._activeMode = activeMode
        self._selectedGameMode = selectedGameMode
        self._selectedBoardSize = selectedBoardSize
        self._difficulty = difficulty
        self._selectedSkinRaw = selectedSkinRaw
        self._selectedPaletteRaw = selectedPaletteRaw
        self.onlineAvailable = onlineAvailable
        self.onOnlinePlay = onOnlinePlay
        self.onOpenTutorial = onOpenTutorial
    }

    private let difficultyNames = ["Easy", "Normal", "Medium", "Hard", "Super Hard"]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                NeoGridSectionCard(title: "PLAYERS", icon: "person.2.fill", accent: ApplePieceTheme.xColor) {
                    Picker("Game", selection: $activeMode) {
                        Text("Play Bot").tag(MatchMode.bot)
                        Text("Two Players").tag(MatchMode.localPassAndPlay)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)

                    Button(action: onOnlinePlay) {
                        HStack {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                            Text("Play Online via Game Center")
                                .fontWeight(.semibold)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(ApplePieceTheme.oColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!onlineAvailable)
                }

                NeoGridSectionCard(title: "ARENA & MODIFIERS", icon: "flame.circle.fill", accent: .orange) {
                    HStack {
                        Text("Grid Size").fontWeight(.semibold)
                        Spacer()
                        Picker("Grid Size", selection: $selectedBoardSize) {
                            ForEach(BoardSize.allCases) { size in
                                Text(size.subtitle).tag(size)
                            }
                        }
                        .labelsHidden()
                    }
                    Divider().opacity(0.25)
                    HStack {
                        Text("Ruleset").fontWeight(.semibold)
                        Spacer()
                        Picker("Ruleset", selection: $selectedGameMode) {
                            ForEach(GameMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .labelsHidden()
                    }
                    Divider().opacity(0.25)
                    Toggle(isOn: $game.isChaosMode) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Chaos Power-Ups").fontWeight(.semibold)
                            Text("Earn energy each turn for Shield, Swap, and 2×2 Bomb.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $game.isFogOfWar) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fog of War").fontWeight(.semibold)
                            Text("Hides distant cells until you scout near them.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $blitzClock.isEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Blitz Turn Clock (10s)").fontWeight(.semibold)
                            Text("Lose the round if your turn timer hits zero.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                NeoGridSectionCard(title: "PIECE SKINS, THEMES & AUDIO", icon: "paintbrush.fill", accent: .purple) {
                    HStack {
                        Text("Piece Icons").fontWeight(.semibold)
                        Spacer()
                        Picker("Piece Icons", selection: $selectedSkinRaw) {
                            ForEach(PieceSkin.allCases) { skin in
                                Text(skin.rawValue).tag(skin.rawValue)
                            }
                        }
                        .labelsHidden()
                    }
                    Divider().opacity(0.25)
                    HStack {
                        Text("Neon Palette").fontWeight(.semibold)
                        Spacer()
                        Picker("Neon Palette", selection: $selectedPaletteRaw) {
                            ForEach(NeonPalette.allCases) { palette in
                                Text(palette.rawValue).tag(palette.rawValue)
                            }
                        }
                        .labelsHidden()
                    }
                    Divider().opacity(0.25)
                    HStack {
                        Text("Glass Surfaces").fontWeight(.semibold)
                        Spacer()
                        Picker("Glass Surfaces", selection: $liquidGlassModeRaw) {
                            ForEach(LiquidGlassMode.availableModes) { mode in
                                Text(mode.rawValue).tag(mode.rawValue)
                            }
                        }
                        .labelsHidden()
                    }
                    if !GlassCapability.isNativeLiquidGlassAvailable {
                        Text("Apple Liquid Glass requires OS 26 or newer — the backup shader renders iOS 18-era devices with near-identical optics.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Divider().opacity(0.25)
                    Toggle("Synthesized Sound Effects", isOn: $soundManager.isSoundEnabled)
                        .fontWeight(.semibold)
                    Toggle("Tactile Haptics", isOn: $soundManager.isHapticsEnabled)
                        .fontWeight(.semibold)
                }

                if activeMode == .bot {
                    NeoGridSectionCard(title: "AI & TUTORIAL COACHING", icon: "cpu.fill", accent: .green) {
                        Picker("Difficulty", selection: $difficulty) {
                            ForEach(1...5, id: \.self) { level in
                                Text(difficultyNames[level - 1]).tag(level)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        Divider().opacity(0.25)
                        Toggle(isOn: Binding(
                            get: { game.isTutorialMode },
                            set: { enabled in
                                game.isTutorialMode = enabled
                                game.updatePrediction()
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tutorial Move Hints").fontWeight(.semibold)
                                Text("Highlights optimal plays during live bot matches.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Button(action: onOpenTutorial) {
                            HStack {
                                Image(systemName: "graduationcap.fill").foregroundStyle(.green)
                                Text("Open 5-Lesson Interactive Tutorial").fontWeight(.semibold)
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ScoreView: View {
    let scoreX: Int
    let scoreO: Int
    let draws: Int
    let winStreak: Int
    let palette: NeonPalette
    let isGameCenterAvailable: Bool
    let onShowLeaderboard: () -> Void
    let onReset: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                HStack(spacing: 12) {
                    NeoGridStatTile(title: "PLAYER X", value: scoreX, symbol: "xmark", color: palette.xColor)
                    NeoGridStatTile(title: "DRAWS", value: draws, symbol: "equal", color: .secondary)
                    NeoGridStatTile(title: "PLAYER O", value: scoreO, symbol: "circle", color: palette.oColor)
                }
                NeoGridSectionCard(title: "CURRENT STREAK", icon: "flame.fill", accent: .orange) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(String(winStreak) + (winStreak == 1 ? " Win in a Row" : " Wins in a Row"))
                                .font(.title2.weight(.bold))
                            Text("Beats Bot & Online rivals to climb the Game Center leaderboard.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "flame.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.orange)
                    }
                }
                NeoGridSectionCard(title: "GAME CENTER & DATA", icon: "trophy.fill", accent: palette.oColor) {
                    Button(action: onShowLeaderboard) {
                        HStack {
                            Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                            Text("View Global Leaderboard").fontWeight(.semibold)
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(palette.oColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!isGameCenterAvailable)
                    if !isGameCenterAvailable {
                        Text("Sign in to Game Center to view rankings.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Divider().opacity(0.25)
                    Button(role: .destructive, action: onReset) {
                        HStack {
                            Image(systemName: "trash")
                            Text("Reset Session Scores").fontWeight(.semibold)
                            Spacer()
                        }
                        .padding(12)
                        .foregroundStyle(.red)
                        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct NeoGridSectionCard<Content: View>: View {
    let title: String
    let icon: String
    let accent: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(accent)
                Text(title)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassStyle(cornerRadius: 22)
    }
}

private struct NeoGridStatTile: View {
    let title: String
    let value: Int
    let symbol: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.title3.weight(.heavy))
                .foregroundStyle(color)
            Text(value, format: .number)
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .monospacedDigit()
            Text(title)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .liquidGlassStyle(cornerRadius: 22)
    }
}

// ----------------------------------------------------------------------------
// Shared BoardView & BoardCell (Laser Victory Beam + Skins + Fog + Shields)
// ----------------------------------------------------------------------------
struct BoardView: View {
    let board: [String]
    let boardSize: BoardSize
    let currentToken: String
    let botCandidateIndex: Int?
    let recommendedIndex: Int?
    let winningLine: [Int]?
    var shieldedCells: Set<Int> = Set()
    var visibleCells: Set<Int>? = nil
    let isGravityDrop: Bool
    let lastPlacedIndex: Int?
    let lastDropRows: Int
    let moveAnimationID: Int
    let isGameOver: Bool
    let isBotTurn: Bool
    let isOnlineOpponentTurn: Bool
    var skin: PieceSkin = .classic
    var palette: NeonPalette = .crimsonCobalt
    let selectCell: (Int) -> Void

    private var gridSpacing: CGFloat {
        switch boardSize.dimension {
        case 3: return 12
        case 4: return 9
        case 5: return 7
        case 8: return 4
        default: return 3
        }
    }

    private var trayPadding: CGFloat {
        boardSize.dimension >= 8 ? 8 : 14
    }

    private var trayRadius: CGFloat {
        boardSize.dimension >= 8 ? 18 : 26
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let n = boardSize.dimension
            let count = n * n
            let trayShape = RoundedRectangle(cornerRadius: trayRadius, style: .continuous)
            let cellSide = max(14, (side - trayPadding * 2 - gridSpacing * CGFloat(n - 1)) / CGFloat(n))
            ZStack {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: n),
                    spacing: gridSpacing
                ) {
                    ForEach(0..<count, id: \.self) { index in
                        let isFogged = (visibleCells != nil && !(visibleCells?.contains(index) ?? true))
                        let rawPiece = board.indices.contains(index) ? board[index] : ""
                        let piece = isFogged ? "" : rawPiece
                        let cellDisabled = isGameOver || isBotTurn || isOnlineOpponentTurn
                        BoardCell(
                            index: index,
                            dimension: n,
                            cellSide: cellSide,
                            gridSpacing: gridSpacing,
                            piece: piece,
                            currentToken: currentToken,
                            previewToken: (cellDisabled || !piece.isEmpty) ? nil : currentToken,
                            isBotConsidering: botCandidateIndex == index,
                            isRecommendedMove: recommendedIndex == index && piece.isEmpty,
                            isWinningCell: winningLine?.contains(index) == true,
                            isShielded: shieldedCells.contains(index),
                            isFogged: isFogged,
                            isGravityDrop: isGravityDrop,
                            isLastPlaced: lastPlacedIndex == index,
                            lastDropRows: lastDropRows,
                            moveAnimationID: moveAnimationID,
                            isDisabled: cellDisabled,
                            skin: skin,
                            palette: palette,
                            action: { selectCell(index) }
                        )
                        .aspectRatio(1, contentMode: .fit)
                    }
                }
                .id(boardSize)
                .padding(trayPadding)

                if let winningLine, let first = winningLine.first, board.indices.contains(first), !board[first].isEmpty {
                    let winColor = board[first] == "X" ? palette.xColor : palette.oColor
                    LaserVictoryBeam(
                        winningLine: winningLine,
                        dimension: n,
                        trayPadding: trayPadding,
                        gridSpacing: gridSpacing,
                        color: winColor
                    )
                }
            }
            .appleBoardGlass(in: trayShape)
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tic Tac Toe board")
    }
}

struct BoardCell: View {
    let index: Int
    let dimension: Int
    let cellSide: CGFloat
    let gridSpacing: CGFloat
    let piece: String
    let currentToken: String
    let previewToken: String?
    let isBotConsidering: Bool
    let isRecommendedMove: Bool
    let isWinningCell: Bool
    let isShielded: Bool
    let isFogged: Bool
    let isGravityDrop: Bool
    let isLastPlaced: Bool
    let lastDropRows: Int
    let moveAnimationID: Int
    let isDisabled: Bool
    let skin: PieceSkin
    let palette: NeonPalette
    let action: () -> Void

    @State private var isHovering = false

    private var cellRadius: CGFloat {
        max(5, min(18, cellSide * 0.22))
    }

    private var glyphFontSize: CGFloat {
        max(11, min(46, cellSide * 0.54))
    }

    private func tokenColor(_ token: String) -> Color {
        token == "X" ? palette.xColor : palette.oColor
    }

    var body: some View {
        Button(action: action) {
            cellContent
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        #if !os(tvOS)
        .onHover { hovering in
            isHovering = hovering
        }
        #endif
        .accessibilityLabel(cellDescription)
        .accessibilityHint(piece.isEmpty && !isDisabled ? "Double tap to place a piece." : "")
    }

    private var cellContent: some View {
        let cellShape = RoundedRectangle(cornerRadius: cellRadius, style: .continuous)
        let isHighlighted = (isHovering && previewToken != nil) || isBotConsidering || isRecommendedMove
        let shouldAnimateGravity = isGravityDrop && isLastPlaced
        return ZStack {
            Color.clear
                .appleBoardGlass(
                    enabled: dimension <= 8,
                    in: cellShape,
                    tint: activeTintColor,
                    interactive: !isDisabled && dimension <= 5
                )
                .overlay(
                    cellShape
                        .strokeBorder(
                            borderColor,
                            lineWidth: (isWinningCell || isRecommendedMove || isShielded) ? 2 : (dimension <= 8 ? 0 : 1)
                        )
                )
                .gravityGlassStretch(
                    isActive: shouldAnimateGravity,
                    rowsFallen: lastDropRows,
                    triggerID: moveAnimationID
                )

            if isFogged {
                Image(systemName: "cloud.fog.fill")
                    .font(.system(size: glyphFontSize * 0.55))
                    .foregroundStyle(.secondary.opacity(0.35))
            } else {
                pieceGlyph
                    .gravityDropPiece(
                        isActive: shouldAnimateGravity,
                        rowsFallen: lastDropRows,
                        cellStep: cellSide + gridSpacing,
                        triggerID: moveAnimationID
                    )
            }

            if isShielded {
                Image(systemName: "shield.fill")
                    .font(.system(size: max(8, cellSide * 0.22)))
                    .foregroundStyle(.cyan)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .rotationEffect(.degrees(isWinningCell ? -4 : (isHighlighted && dimension <= 5 ? -2.5 : 0)))
        .scaleEffect(isHighlighted && dimension <= 5 ? 1.02 : 1.0)
        .animation(GameAnimations.piecePlaceSpring, value: piece)
        .animation(GameAnimations.cellHoverEase, value: isHovering)
        .animation(GameAnimations.botScanEase, value: isBotConsidering)
    }

    @ViewBuilder
    private var pieceGlyph: some View {
        if !piece.isEmpty {
            Image(systemName: skin.symbol(for: piece))
                .font(.system(size: glyphFontSize, weight: .heavy, design: .rounded))
                .foregroundStyle(tokenColor(piece))
                .transition(.scale(scale: 0.72).combined(with: .opacity))
        } else if isRecommendedMove {
            Image(systemName: "sparkles")
                .font(.system(size: glyphFontSize * 0.65, weight: .bold, design: .rounded))
                .foregroundStyle(.green.opacity(0.85))
        } else if isHovering, let previewToken {
            Image(systemName: skin.symbol(for: previewToken))
                .font(.system(size: glyphFontSize * 0.9, weight: .bold, design: .rounded))
                .foregroundStyle(tokenColor(previewToken).opacity(0.26))
        } else if isBotConsidering {
            Image(systemName: skin.symbol(for: currentToken))
                .font(.system(size: glyphFontSize * 0.9, weight: .bold, design: .rounded))
                .foregroundStyle(tokenColor(currentToken).opacity(0.32))
        }
    }

    private var activeTintColor: Color? {
        if isWinningCell, !piece.isEmpty { return tokenColor(piece) }
        if isShielded { return .cyan }
        if isRecommendedMove { return .green }
        if isHovering, let previewToken { return tokenColor(previewToken) }
        if isBotConsidering { return tokenColor(currentToken) }
        return nil
    }

    private var borderColor: Color {
        if isWinningCell, !piece.isEmpty { return tokenColor(piece).opacity(0.85) }
        if isShielded { return .cyan.opacity(0.80) }
        if isRecommendedMove { return .green.opacity(0.85) }
        if isHovering, let previewToken { return tokenColor(previewToken).opacity(0.35) }
        if isBotConsidering { return tokenColor(currentToken).opacity(0.40) }
        return .primary.opacity(0.12)
    }

    private var cellDescription: String {
        let row = index / dimension + 1
        let column = index % dimension + 1
        let status = isFogged ? "fogged" : (piece.isEmpty ? "empty" : piece)
        return "Row " + String(row) + ", column " + String(column) + ", " + status
    }
}
#endif // !os(watchOS)

// ----------------------------------------------------------------------------
// tvOS & visionOS root (TabView based, full Wave 1-3 feature parity)
// ----------------------------------------------------------------------------
#if os(tvOS) || os(visionOS)
struct ContentView: View {
    @EnvironmentObject private var gameManager: OnlineGameManager
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var selectedBoardSize: BoardSize = .three
    @State private var selectedSection: AppSection = .play
    @State private var showWhatsNew = false
    @State private var showHowToPlay = false
    @State private var showTutorial = false
    @State private var showPiecePicker = false

    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false
    @AppStorage("selectedPieceSkin") private var selectedPieceSkinRaw = PieceSkin.classic.rawValue
    @AppStorage("selectedNeonPalette") private var selectedNeonPaletteRaw = NeonPalette.crimsonCobalt.rawValue

    private var activeSkin: PieceSkin {
        PieceSkin(rawValue: selectedPieceSkinRaw) ?? .classic
    }

    private var activePalette: NeonPalette {
        NeonPalette(rawValue: selectedNeonPaletteRaw) ?? .crimsonCobalt
    }

    var body: some View {
        ZStack {
            NeoGridAmbientBackground(activeToken: game.currentToken, palette: activePalette)
                .ignoresSafeArea()

            TabView(selection: $selectedSection) {
                GameView(
                    game: game,
                    activeMode: $activeMode,
                    selectedBoardSize: $selectedBoardSize,
                    selectedGameMode: $selectedGameMode,
                    opponentName: gameManager.opponentName,
                    skin: activeSkin,
                    palette: activePalette,
                    onNewGame: newGameRequested,
                    onOnlinePlay: gameManager.presentMatchmakerInterface
                )
                .tabItem { Label("Play", systemImage: "gamecontroller.fill") }
                .tag(AppSection.play)

                UltimateTicTacToeView()
                    .tabItem { Label("Ultimate", systemImage: "square.grid.3x3.square") }
                    .tag(AppSection.ultimate)

                DailyPuzzleView()
                    .tabItem { Label("Puzzle", systemImage: "calendar.badge.clock") }
                    .tag(AppSection.dailyPuzzle)

                BossCampaignView { boss in
                    launchBossBattle(boss)
                }
                .tabItem { Label("Campaign", systemImage: "crown.fill") }
                .tag(AppSection.campaign)

                TournamentBracketView()
                    .tabItem { Label("Tournament", systemImage: "person.3.sequence.fill") }
                    .tag(AppSection.tournament)

                GameOptionsView(
                    game: game,
                    activeMode: $activeMode,
                    selectedGameMode: $selectedGameMode,
                    selectedBoardSize: $selectedBoardSize,
                    difficulty: Binding(
                        get: { difficultyManager.selectedLevel },
                        set: setDifficulty
                    ),
                    selectedSkinRaw: $selectedPieceSkinRaw,
                    selectedPaletteRaw: $selectedNeonPaletteRaw,
                    onlineAvailable: gameManager.isPlayerAuthenticated,
                    onOnlinePlay: gameManager.presentMatchmakerInterface,
                    onOpenTutorial: { showTutorial = true }
                )
                .tabItem { Label("Options", systemImage: "slider.horizontal.3") }
                .tag(AppSection.options)

                ScoreView(
                    scoreX: game.scoreX,
                    scoreO: game.scoreO,
                    draws: game.drawCount,
                    winStreak: game.winStreak,
                    palette: activePalette,
                    isGameCenterAvailable: gameManager.isPlayerAuthenticated,
                    onShowLeaderboard: gameManager.presentLeaderboard,
                    onReset: game.resetScores
                )
                .tabItem { Label("Score", systemImage: "trophy.fill") }
                .tag(AppSection.score)
            }
        }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewView(isPresented: $showWhatsNew)
        }
        .sheet(isPresented: $showHowToPlay, onDismiss: { hasSeenHowToPlay = true }) {
            HowToPlayView(isPresented: $showHowToPlay)
        }
        .sheet(isPresented: $showTutorial) {
            TutorialView(
                isPresented: $showTutorial,
                difficulty: Binding(
                    get: { difficultyManager.selectedLevel },
                    set: { level in
                        difficultyManager.saveDifficultyToCloud(level: level)
                        game.botLevel = level
                    }
                ),
                onStartGuidedBotGame: { chosenLevel in
                    startGuidedBotTutorial(level: chosenLevel)
                }
            )
        }
        .sheet(isPresented: $showPiecePicker) {
            PiecePickerSheet(humanPiece: $game.humanPiece) {
                showPiecePicker = false
                startFreshGame()
            }
        }
        .sheet(isPresented: $gameManager.showFirstTurnVote) {
            FirstTurnVoteSheet(
                opponentName: gameManager.opponentName,
                localVote: gameManager.localVote,
                remoteVote: gameManager.remoteVote,
                resolvedDecision: gameManager.resolvedFirstTurn,
                onVote: { vote in
                    gameManager.submitFirstTurnVote(vote)
                }
            )
        }
        .alert("Opponent Disconnected", isPresented: $game.opponentDisconnected) {
            Button("OK", action: endOnlineMatch)
        } message: {
            Text("Your opponent left the game.")
        }
        .onAppear(perform: setupGame)
        .onChange(of: selectedGameMode) { _, newMode in
            game.activeGameMode = newMode
            startFreshGame()
            if activeMode == .online {
                gameManager.sendBoardConfig(boardSizeRaw: selectedBoardSize.dimension, gameModeRaw: newMode.rawValue)
            }
        }
        .onChange(of: selectedBoardSize) { _, newSize in
            game.boardSize = newSize
            startFreshGame()
            if activeMode == .online {
                gameManager.sendBoardConfig(boardSizeRaw: newSize.dimension, gameModeRaw: selectedGameMode.rawValue)
            }
        }
        .onChange(of: activeMode) { _, newMode in
            guard gameManager.currentMatch == nil else { return }
            game.matchMode = newMode
            game.activeBossID = nil

            if newMode == .bot {
                showPiecePicker = true
            } else {
                game.isTutorialMode = false
                game.humanPiece = "X"
                startFreshGame()
            }
        }
        .onChange(of: gameManager.currentMatch == nil) { _, isNil in
            if !isNil {
                selectedSection = .play
                activeMode = .online
                game.matchMode = .online
                game.isTutorialMode = false
                game.activeBossID = nil
                if let isFirst = gameManager.pendingIsFirst {
                    activateOnlineSession(isFirst: isFirst)
                }
            }
        }
    }

    // MARK: - Helpers & Actions

    private func setDifficulty(_ level: Int) {
        difficultyManager.saveDifficultyToCloud(level: level)
        game.botLevel = level
        if activeMode == .bot {
            startFreshGame()
        }
    }

    private func launchBossBattle(_ boss: GridBoss) {
        selectedSection = .play
        activeMode = .bot
        selectedBoardSize = boss.boardSize
        selectedGameMode = boss.gameMode
        game.matchMode = .bot
        game.boardSize = boss.boardSize
        game.activeGameMode = boss.gameMode
        game.botLevel = boss.botLevel
        game.activeBossID = boss.id
        game.isTutorialMode = false
        game.humanPiece = "X"
        game.startNewGame(keepPiece: true)
    }

    private func startGuidedBotTutorial(level: Int) {
        difficultyManager.saveDifficultyToCloud(level: level)
        selectedSection = .play
        activeMode = .bot
        game.matchMode = .bot
        game.botLevel = level
        game.isTutorialMode = true
        game.humanPiece = "X"
        game.startNewGame(keepPiece: true)
    }

    private func newGameRequested() {
        if activeMode == .online {
            game.startNewGame(keepPiece: true)
            gameManager.requestNewVoteSession()
        } else if activeMode == .bot {
            showPiecePicker = true
        } else {
            startFreshGame()
        }
    }

    private func setupGame() {
        game.onlineManager = gameManager
        game.matchMode = activeMode
        game.activeGameMode = selectedGameMode
        game.boardSize = selectedBoardSize
        game.botLevel = difficultyManager.selectedLevel
        difficultyManager.fetchDifficulty()
        setupOnlineMoveListener()
        game.updatePrediction()

        if gameManager.currentMatch != nil {
            selectedSection = .play
            activeMode = .online
            game.matchMode = .online
            game.isTutorialMode = false
            if let isFirst = gameManager.pendingIsFirst {
                activateOnlineSession(isFirst: isFirst)
            }
        }

        if !hasSeenHowToPlay {
            showHowToPlay = true
            if lastTrackedVersion.isEmpty,
               let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                lastTrackedVersion = version
            }
        } else if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                  lastTrackedVersion != version {
            showWhatsNew = true
            lastTrackedVersion = version
        }
    }

    private func activateOnlineSession(isFirst: Bool) {
        selectedSection = .play
        activeMode = .online
        game.matchMode = .online
        game.isTutorialMode = false
        game.humanPiece = isFirst ? "X" : "O"
        game.currentToken = "X"
        game.startNewGame(keepPiece: true)
    }

    private func setupOnlineMoveListener() {
        gameManager.onMoveReceived = { index in
            game.receiveOnlineMove(index: index)
        }
        gameManager.onOpponentDisconnected = {
            game.opponentDisconnected = true
        }
        gameManager.onMatchStarted = { isFirst in
            activateOnlineSession(isFirst: isFirst)
        }
        gameManager.onResetReceived = {
            game.startNewGame(keepPiece: true)
        }
        gameManager.onBoardConfigReceived = { sizeRaw, modeRaw in
            if let size = BoardSize.allCases.first(where: { $0.dimension == sizeRaw }) {
                selectedBoardSize = size
                game.boardSize = size
            }
            if let mode = GameMode(rawValue: modeRaw) {
                selectedGameMode = mode
                game.activeGameMode = mode
            }
            game.startNewGame(keepPiece: true)
        }
    }

    private func startFreshGame() {
        game.matchMode = activeMode
        game.boardSize = selectedBoardSize
        game.activeGameMode = selectedGameMode
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame(keepPiece: true)
    }

    private func endOnlineMatch() {
        gameManager.currentMatch?.disconnect()
        gameManager.currentMatch = nil
        gameManager.pendingIsFirst = nil
        activeMode = .bot
        game.matchMode = .bot
        game.opponentDisconnected = false
        startFreshGame()
    }
}
#endif // os(tvOS) || os(visionOS)

// ============================================================================
// MARK: - 4. Apple Watch (watchOS) — TabView Studio with scrolling tabs
//         Scope: 3×3 and 4×4 grids ONLY (BoardSize.watchSizes).
// ============================================================================
#if os(watchOS)

private enum WatchStudioTab: Hashable {
    case play
    case dailyPuzzle
    case options
}

struct ContentView: View {
    @StateObject private var game: GameViewModel
    @StateObject private var difficultyManager = BotDifficultyManager()
    @State private var selectedTab: WatchStudioTab = .play

    @AppStorage("selectedPieceSkin") private var selectedPieceSkinRaw = PieceSkin.classic.rawValue
    @AppStorage("selectedNeonPalette") private var selectedNeonPaletteRaw = NeonPalette.crimsonCobalt.rawValue

    @ObservedObject private var soundManager = SoundAndHaptics.shared
    // Observed directly so Blitz Clock toggles/countdown ticks re-render the UI.
    @ObservedObject private var blitzClock: BlitzClockManager

    private var activeSkin: PieceSkin {
        PieceSkin(rawValue: selectedPieceSkinRaw) ?? .classic
    }

    private var activePalette: NeonPalette {
        NeonPalette(rawValue: selectedNeonPaletteRaw) ?? .crimsonCobalt
    }

    init() {
        let viewModel = GameViewModel()
        _game = StateObject(wrappedValue: viewModel)
        _blitzClock = ObservedObject(wrappedValue: viewModel.blitzClock)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                ScrollView(showsIndicators: false) {
                    WatchPlayTab(
                        game: game,
                        blitzClock: blitzClock,
                        skin: activeSkin,
                        palette: activePalette,
                        onNewGame: { game.startNewGame(keepPiece: true) }
                    )
                }
                // watchOS renders navigation titles inline by default, which
                // keeps "NEO-GRID" clear of the status row above the content.
                .navigationTitle("NEO-GRID")
            }
            .tabItem { Label("Play", systemImage: "gamecontroller.fill") }
            .tag(WatchStudioTab.play)

            NavigationStack {
                ScrollView(showsIndicators: false) {
                    WatchDailyPuzzleView()
                }
                .navigationTitle("Daily Puzzle")
            }
            .tabItem { Label("Puzzle", systemImage: "calendar.badge.clock") }
            .tag(WatchStudioTab.dailyPuzzle)

            NavigationStack {
                ScrollView(showsIndicators: false) {
                    WatchOptionsTab(
                        game: game,
                        blitzClock: blitzClock,
                        soundManager: soundManager,
                        difficultyManager: difficultyManager,
                        selectedSkinRaw: $selectedPieceSkinRaw,
                        selectedPaletteRaw: $selectedNeonPaletteRaw,
                        onResetScores: game.resetScores,
                        onDifficultyChange: { level in
                            difficultyManager.saveDifficultyToCloud(level: level)
                            game.botLevel = level
                        }
                    )
                }
                .navigationTitle("Options")
            }
            .tabItem { Label("Options", systemImage: "slider.horizontal.3") }
            .tag(WatchStudioTab.options)
        }
        .onAppear(perform: setupWatchGame)
    }

    private func setupWatchGame() {
        // Hard scope guard: watch never plays 5×5-15×15 or Ultimate 9×9.
        if !BoardSize.watchSizes.contains(game.boardSize) {
            game.boardSize = .three
        }
        game.matchMode = .bot
        game.activeGameMode = .classic
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame()
    }
}

// ----------------------------------------------------------------------------
// Play tab: grid switcher (3×3 / 4×4), status, skins, chaos power-ups, new game
// ----------------------------------------------------------------------------
private struct WatchPlayTab: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    let skin: PieceSkin
    let palette: NeonPalette
    let onNewGame: () -> Void

    private var visibleCells: Set<Int>? {
        guard game.isFogOfWar, !game.isGameOver else { return nil }
        return ChaosArenaState.visibleIndices(
            board: game.board,
            dimension: game.boardSize.dimension,
            viewerToken: game.humanPiece
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            statusHeader
            gridSwitcher

            if game.isChaosMode, !game.isGameOver {
                chaosPowerUps
            }

            if let tieHint = game.prediction.tieHintMessage {
                Text(tieHint)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            watchBoard

            Button {
                onNewGame()
            } label: {
                Label("New Game", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 6)
    }

    private var statusHeader: some View {
        VStack(spacing: 4) {
            HStack {
                Text("X " + String(game.scoreX))
                    .foregroundStyle(palette.xColor)
                Spacer()
                Text("D " + String(game.drawCount))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("O " + String(game.scoreO))
                    .foregroundStyle(palette.oColor)
            }
            .font(.caption2.weight(.bold))

            Text(game.resultMessage ?? game.turnOwnerLabel)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)

            if blitzClock.isEnabled && !game.isGameOver {
                Label(
                    "Blitz " + String(blitzClock.remainingSeconds) + "s",
                    systemImage: blitzClock.remainingSeconds <= 3 ? "exclamationmark.triangle.fill" : "timer"
                )
                .font(.caption2.weight(.bold))
                .foregroundStyle(blitzClock.remainingSeconds <= 3 ? .red : .orange)
            }
        }
    }

    private var gridSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(BoardSize.watchSizes) { size in
                Button {
                    guard game.boardSize != size else { return }
                    game.boardSize = size
                    game.startNewGame(keepPiece: true)
                } label: {
                    Text(size.title)
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(game.boardSize == size ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var chaosPowerUps: some View {
        let energy = game.chaosState.energy(for: game.currentToken)
        return VStack(spacing: 4) {
            HStack {
                Label("Energy " + String(energy) + "/6", systemImage: "bolt.fill")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.yellow)
                Spacer()
            }
            HStack(spacing: 4) {
                ForEach(ChaosPowerUp.allCases) { powerUp in
                    let isArmed = game.chaosState.armedPowerUp == powerUp
                    let canAfford = energy >= powerUp.cost
                    Button {
                        game.armPowerUp(powerUp)
                    } label: {
                        Image(systemName: powerUp.symbol)
                            .font(.caption2.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isArmed ? Color.yellow.opacity(0.35) : Color.primary.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAfford)
                }
            }
            if let armed = game.chaosState.armedPowerUp {
                Text(armed.rawValue + " armed — tap a tile.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var watchBoard: some View {
        let n = game.boardSize.dimension
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: n)
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(0..<(n * n), id: \.self) { idx in
                watchCell(idx: idx)
            }
        }
    }

    private func watchCell(idx: Int) -> some View {
        let n = game.boardSize.dimension
        let token = game.board.indices.contains(idx) ? game.board[idx] : ""
        let isFogged = visibleCells.map { !$0.contains(idx) } ?? false
        let isWinning = game.winningLine?.contains(idx) == true
        let isShielded = game.chaosState.shieldedCells.contains(idx)
        let isBotThinking = !game.isGameOver && game.currentToken == game.botPiece
        let borderColor: Color = {
            if isWinning, !token.isEmpty { return token == "X" ? palette.xColor : palette.oColor }
            if isShielded { return .cyan.opacity(0.8) }
            return .primary.opacity(0.15)
        }()
        return Button {
            game.humanTapped(idx)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: isWinning || isShielded ? 2 : 1)
                    )

                if isFogged {
                    Image(systemName: "cloud.fog.fill")
                        .font(.system(size: n == 3 ? 12 : 9))
                        .foregroundStyle(.secondary.opacity(0.4))
                } else if !token.isEmpty {
                    Image(systemName: skin.symbol(for: token))
                        .font(.system(size: n == 3 ? 17 : 12, weight: .heavy))
                        .foregroundStyle(token == "X" ? palette.xColor : palette.oColor)
                }

                if isShielded {
                    Image(systemName: "shield.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.cyan)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(3)
                }
            }
            .aspectRatio(1, contentMode: .fit)
        }
        .buttonStyle(.plain)
        .disabled(game.isGameOver || isBotThinking)
    }
}

// ----------------------------------------------------------------------------
// Options tab: chaos / fog / blitz / audio toggles, skin, palette, difficulty
// ----------------------------------------------------------------------------
private struct WatchOptionsTab: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    @ObservedObject var soundManager: SoundAndHaptics
    @ObservedObject var difficultyManager: BotDifficultyManager
    @Binding var selectedSkinRaw: String
    @Binding var selectedPaletteRaw: String
    let onResetScores: () -> Void
    let onDifficultyChange: (Int) -> Void

    @AppStorage("liquidGlassMode") private var glassModeRaw = LiquidGlassMode.apple.rawValue

    private let difficultyNames = ["Easy", "Normal", "Medium", "Hard", "Super Hard"]

    var body: some View {
        VStack(spacing: 10) {
            Toggle(isOn: $game.isChaosMode) {
                Label("Chaos Power-Ups", systemImage: "bolt.fill")
                    .font(.caption2.weight(.bold))
            }
            .onChange(of: game.isChaosMode) { _, _ in
                game.startNewGame(keepPiece: true)
            }

            Toggle(isOn: $game.isFogOfWar) {
                Label("Fog of War", systemImage: "cloud.fog.fill")
                    .font(.caption2.weight(.bold))
            }

            Toggle(isOn: $blitzClock.isEnabled) {
                Label("Blitz Clock (10s)", systemImage: "timer")
                    .font(.caption2.weight(.bold))
            }

            Toggle(isOn: $soundManager.isSoundEnabled) {
                Label("Sound Effects", systemImage: "speaker.wave.2.fill")
                    .font(.caption2.weight(.bold))
            }

            Toggle(isOn: $soundManager.isHapticsEnabled) {
                Label("Haptics", systemImage: "hand.tap.fill")
                    .font(.caption2.weight(.bold))
            }

            Divider()

            Picker("Piece Skin", selection: $selectedSkinRaw) {
                ForEach(PieceSkin.allCases) { skin in
                    Text(skin.rawValue).tag(skin.rawValue)
                }
            }
            .font(.caption2.weight(.bold))

            Picker("Neon Palette", selection: $selectedPaletteRaw) {
                ForEach(NeonPalette.allCases) { palette in
                    Text(palette.rawValue).tag(palette.rawValue)
                }
            }
            .font(.caption2.weight(.bold))

            Picker("Glass Surfaces", selection: $glassModeRaw) {
                ForEach(LiquidGlassMode.availableModes) { mode in
                    Text(mode.rawValue).tag(mode.rawValue)
                }
            }
            .font(.caption2.weight(.bold))

            Picker("Ruleset", selection: Binding(
                get: { game.activeGameMode },
                set: { mode in
                    game.activeGameMode = mode
                    game.startNewGame(keepPiece: true)
                }
            )) {
                ForEach(GameMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .font(.caption2.weight(.bold))

            Picker("Bot Level", selection: Binding(
                get: { difficultyManager.selectedLevel },
                set: { onDifficultyChange($0) }
            )) {
                ForEach(1...5, id: \.self) { level in
                    Text(difficultyNames[level - 1]).tag(level)
                }
            }
            .font(.caption2.weight(.bold))

            Divider()

            Button(role: .destructive) {
                onResetScores()
            } label: {
                Label("Reset Scores", systemImage: "trash")
                    .font(.caption2.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
    }
}

// ----------------------------------------------------------------------------
// Compact watch Daily Puzzle sharing streak storage with the studio version
// ----------------------------------------------------------------------------
private struct WatchDailyPuzzleView: View {
    @AppStorage("dailyPuzzleStreak") private var dailyStreak: Int = 0
    @AppStorage("lastSolvedDayKey") private var lastSolvedDayKey: String = ""

    @State private var board: [String] = Array(repeating: "", count: 9)
    @State private var isSolved: Bool = false
    @State private var feedbackMessage: String? = nil

    private var todaysPuzzle: DailyPuzzle {
        DailyPuzzleLibrary.todaysPuzzle
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label(String(dailyStreak) + "d Streak", systemImage: "flame.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.orange)
                Spacer()
            }

            VStack(spacing: 3) {
                Text(todaysPuzzle.title)
                    .font(.caption2.weight(.bold))
                Text(todaysPuzzle.objective)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<9, id: \.self) { idx in
                    puzzleCell(idx)
                }
            }

            if let feedbackMessage {
                Text(feedbackMessage)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isSolved ? .green : .orange)
                    .multilineTextAlignment(.center)
            }

            Button {
                loadPuzzle()
            } label: {
                Label("Reset Puzzle", systemImage: "arrow.clockwise")
                    .font(.caption2.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 6)
        .onAppear(perform: loadPuzzle)
    }

    private func puzzleCell(_ idx: Int) -> some View {
        let token = board.indices.contains(idx) ? board[idx] : ""
        let isWinningMove = isSolved && todaysPuzzle.winningMoves.contains(idx)
        return Button {
            guard token.isEmpty, !isSolved else { return }
            board[idx] = "X"
            if todaysPuzzle.winningMoves.contains(idx) {
                isSolved = true
                feedbackMessage = "Solved! " + todaysPuzzle.explanation
                SoundAndHaptics.shared.playWinFanfare()
                if lastSolvedDayKey != DailyPuzzleLibrary.todayKey {
                    lastSolvedDayKey = DailyPuzzleLibrary.todayKey
                    dailyStreak += 1
                }
            } else {
                feedbackMessage = "Not quite — tap Reset to retry."
                SoundAndHaptics.shared.playDrawTone()
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isWinningMove ? Color.green : Color.primary.opacity(0.15), lineWidth: isWinningMove ? 2 : 1)
                    )
                if !token.isEmpty {
                    Image(systemName: token == "X" ? "xmark" : "circle")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(ApplePieceTheme.gradient(for: token))
                }
            }
            .aspectRatio(1, contentMode: .fit)
        }
        .buttonStyle(.plain)
        .disabled(!token.isEmpty || isSolved)
    }

    private func loadPuzzle() {
        board = todaysPuzzle.board
        isSolved = false
        feedbackMessage = nil
    }
}
#endif // os(watchOS)

#Preview {
    ContentView()
        .environmentObject(OnlineGameManager())
}
