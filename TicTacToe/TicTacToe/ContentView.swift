import SwiftUI
import GameKit

// ============================================================================
// MARK: - 1. Shared App Sections & Adaptable Navigation (iOS, iPadOS, macOS, tvOS, visionOS)
//         watchOS keeps its own compact TabView implementation further below.
// ============================================================================
#if !os(watchOS)

enum AppSection: Hashable {
    case play
    case ultimate
    case dailyPuzzle
    case puzzleEditor
    case communityPuzzle
    case campaign
    case tournament
    case achievements
    case options
    case score
}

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

    @AppStorage("appAppearance") private var appearance = 0
    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true
    @AppStorage("liquidGlassMode") private var storedGlassModeRaw = LiquidGlassMode.apple.rawValue
    @AppStorage("selectedPieceSkin") private var selectedPieceSkinRaw = PieceSkin.classic.rawValue
    @AppStorage("selectedNeonPalette") private var selectedNeonPaletteRaw = NeonPalette.crimsonCobalt.rawValue

    private var activeSkin: PieceSkin {
        PieceSkin(rawValue: selectedPieceSkinRaw) ?? .classic
    }

    private var activePalette: NeonPalette {
        NeonPalette(fromStoredRaw: selectedNeonPaletteRaw)
    }


    @TabContentBuilder<AppSection>
    private var arenasTabSection: some TabContent<AppSection> {
        TabSection("Arenas") {
            Tab("Ultimate 9×9", systemImage: "square.grid.3x3.square", value: AppSection.ultimate) {
                NavigationStack {
                    UltimateTicTacToeView()
                        .navigationTitle("Ultimate 9×9")
                }
            }

            Tab("Campaign", systemImage: "crown.fill", value: AppSection.campaign) {
                campaignTabContent
            }

            Tab("Tournament", systemImage: "person.3.sequence.fill", value: AppSection.tournament) {
                NavigationStack {
                    TournamentBracketView()
                        .navigationTitle("Tournament")
                }
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
    }

    @TabContentBuilder<AppSection>
    private var studioTabSection: some TabContent<AppSection> {
        #if !os(tvOS)
        TabSection("Studio") {
            Tab("Puzzle Editor", systemImage: "pencil.and.ruler.fill", value: AppSection.puzzleEditor) {
                NavigationStack {
                    PuzzleEditorView()
                        .navigationTitle("Puzzle Editor")
                }
            }

            Tab("Community", systemImage: "icloud.fill", value: AppSection.communityPuzzle) {
                NavigationStack {
                    CommunityPuzzleView()
                        .navigationTitle("Community Puzzles")
                }
            }

            Tab("Achievements", systemImage: "rosette", value: AppSection.achievements) {
                NavigationStack {
                    AchievementsView()
                        .navigationTitle("Achievements")
                }
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
        #endif
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearance {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    var body: some View {
        TabView(selection: $selectedSection) {
            Tab("Play", systemImage: "gamecontroller.fill", value: AppSection.play) {
                playTabContent
            }

            Tab("Puzzles", systemImage: "calendar.badge.clock", value: AppSection.dailyPuzzle) {
                NavigationStack {
                    DailyPuzzleView()
                        .navigationTitle("Daily Puzzle")
                }
            }

            Tab("Score", systemImage: "trophy.fill", value: AppSection.score) {
                scoreTabContent
            }

            Tab("Options", systemImage: "slider.horizontal.3", value: AppSection.options) {
                optionsTabContent
            }

            arenasTabSection
            studioTabSection
        }
        .tabViewStyle(.sidebarAdaptable)
        #if os(iOS) || os(macOS)
        .tabViewSidebarFooter {
            sidebarStandingsFooter
        }
        #endif
        #if os(macOS)
        .focusedSceneValue(\.newGameAction, newGameRequested)
        .focusedSceneValue(\.undoMoveAction, { game.undoMove() })
        .focusedSceneValue(\.canUndoMove, game.canUndo)
        #endif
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
        .onAppear {
            setupGame()
            applyPendingDeepLink()
        }
        .onChange(of: storedGlassModeRaw) { _, newRaw in
            useLiquidGlass = (LiquidGlassMode(rawValue: newRaw)?.resolved != .none)
        }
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

    #if os(iOS) || os(macOS)
    @ToolbarContentBuilder
    private var playToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                showTutorial = true
            } label: {
                Label("Tutorial", systemImage: "graduationcap")
            }

            Button(action: newGameRequested) {
                Label("New Game", systemImage: "plus")
            }
            .keyboardShortcut("n", modifiers: .command)

            Menu {
                Menu("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag(0)
                        Text("Light").tag(1)
                        Text("Dark").tag(2)
                    }
                    .pickerStyle(.inline)

                    Divider()

                    Menu("Liquid Glass") {
                        Picker("Liquid Glass", selection: $storedGlassModeRaw) {
                            ForEach(LiquidGlassMode.availableModes) { mode in
                                Text(mode.rawValue).tag(mode.rawValue)
                            }
                        }
                        .pickerStyle(.inline)
                    }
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

    private var sidebarStandingsFooter: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Image(systemName: activeSkin.xSymbol)
                    .font(.caption2.weight(.bold))
                Text(game.scoreX, format: .number)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(activePalette.xColor)

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "equal")
                    .font(.caption2.weight(.semibold))
                Text(game.drawCount, format: .number)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(.secondary)

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: activeSkin.oSymbol)
                    .font(.caption2.weight(.bold))
                Text(game.scoreO, format: .number)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(activePalette.oColor)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
    #endif

    private var playTabContent: some View {
        NavigationStack {
            ZStack {
                NeoGridAmbientBackground(activeToken: game.currentToken, palette: activePalette)
                    .ignoresSafeArea()

                GameView(
                    game: game,
                    activeMode: $activeMode,
                    selectedBoardSize: $selectedBoardSize,
                    selectedGameMode: $selectedGameMode,
                    opponentName: gameManager.opponentName,
                    useLiquidGlass: useLiquidGlass,
                    skin: activeSkin,
                    palette: activePalette,
                    onNewGame: newGameRequested,
                    onOnlinePlay: gameManager.presentMatchmakerInterface,
                    onSharePlay: startSharePlay,
                    onSelectDifficulty: setDifficulty
                )
            }
            .navigationTitle("NEO-GRID")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            #if os(iOS) || os(macOS)
            .toolbar {
                playToolbar
            }
            #endif
        }
    }

    private var scoreTabContent: some View {
        NavigationStack {
            ScoreView(
                scoreX: game.scoreX,
                scoreO: game.scoreO,
                draws: game.drawCount,
                winStreak: game.winStreak,
                skin: activeSkin,
                palette: activePalette,
                isGameCenterAvailable: gameManager.isPlayerAuthenticated,
                onShowLeaderboard: gameManager.presentLeaderboard,
                onShowRatingLeaderboard: gameManager.presentRatingLeaderboard,
                ratingStore: game.ratingStore,
                onReset: game.resetScores
            )
            .navigationTitle("Score")
        }
    }

    private var optionsTabContent: some View {
        NavigationStack {
            GameOptionsView(
                game: game,
                activeMode: $activeMode,
                selectedGameMode: $selectedGameMode,
                selectedBoardSize: $selectedBoardSize,
                difficulty: Binding(
                    get: { difficultyManager.selectedLevel },
                    set: setDifficulty
                ),
                appearance: $appearance,
                storedGlassModeRaw: $storedGlassModeRaw,
                useLiquidGlass: $useLiquidGlass,
                selectedSkinRaw: $selectedPieceSkinRaw,
                selectedPaletteRaw: $selectedNeonPaletteRaw,
                onlineAvailable: gameManager.isPlayerAuthenticated,
                onOnlinePlay: gameManager.presentMatchmakerInterface,
                onOpenTutorial: { showTutorial = true }
            )
            .navigationTitle("Options")
        }
    }

    private var campaignTabContent: some View {
        NavigationStack {
            BossCampaignView { boss in
                launchBossBattle(boss)
            }
            .navigationTitle("Boss Campaign")
        }
    }

    private func startSharePlay() {
        gameManager.startSharePlayMatch(
            boardSizeRaw: selectedBoardSize.dimension,
            gameModeRaw: selectedGameMode.rawValue
        )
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
        useLiquidGlass = (LiquidGlassMode(rawValue: storedGlassModeRaw)?.resolved != .none)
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
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame(keepPiece: true)
    }

    private func endOnlineMatch() {
        gameManager.currentMatch?.disconnect()
        gameManager.currentMatch = nil
        gameManager.pendingIsFirst = nil
        activeMode = .bot
        game.matchMode = .bot
        game.startNewGame()
    }

    /// Consumes a deep-link launch request queued by an AppIntent
    /// ("Start a Chaos match" / "Start a Gravity Drop game") and configures the
    /// real game engine instead of the Siri snippet-card board.
    private func applyPendingDeepLink() {
        guard let kind = TicTacToeDeepLink.consume() else { return }
        selectedSection = .play
        activeMode = .bot
        game.matchMode = .bot
        game.isTutorialMode = false
        game.activeBossID = nil
        game.humanPiece = "X"

        switch kind {
        case .chaosMatch:
            selectedBoardSize = .three
            selectedGameMode = .classic
            game.boardSize = .three
            game.activeGameMode = .classic
            game.isChaosMode = true
        case .gravityDrop:
            selectedBoardSize = .four
            selectedGameMode = .gravityDrop
            game.boardSize = .four
            game.activeGameMode = .gravityDrop
            game.isChaosMode = false
        }

        game.startNewGame(keepPiece: true)
    }
}

private struct NeoGridAmbientBackground: View {
    let activeToken: String
    let palette: NeonPalette
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let baseOpacity = colorScheme == .dark ? 0.28 : 0.14
        let activeBoost = colorScheme == .dark ? 0.40 : 0.22
        ZStack {
            Color.clear
            RadialGradient(
                colors: [
                    palette.xColor.opacity(activeToken == "X" ? activeBoost : baseOpacity),
                    .clear
                ],
                center: UnitPoint(x: 0.22, y: 0.28),
                startRadius: 10,
                endRadius: 420
            )
            RadialGradient(
                colors: [
                    palette.oColor.opacity(activeToken == "O" ? activeBoost : baseOpacity),
                    .clear
                ],
                center: UnitPoint(x: 0.78, y: 0.72),
                startRadius: 10,
                endRadius: 420
            )
        }
        .animation(.easeInOut(duration: 0.45), value: activeToken)
    }
}

// ============================================================================
// MARK: - 2. GameView
// ============================================================================
private struct GameView: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    @Binding var activeMode: MatchMode
    @Binding var selectedBoardSize: BoardSize
    @Binding var selectedGameMode: GameMode
    let opponentName: String
    let useLiquidGlass: Bool
    let skin: PieceSkin
    let palette: NeonPalette
    let onNewGame: () -> Void
    let onOnlinePlay: () -> Void
    let onSharePlay: () -> Void
    let onSelectDifficulty: (Int) -> Void

    @State private var replayStep: Int?
    @State private var showReplayAnalysis: Bool = true
    @State private var botCandidateIndex: Int?

    init(
        game: GameViewModel,
        activeMode: Binding<MatchMode>,
        selectedBoardSize: Binding<BoardSize>,
        selectedGameMode: Binding<GameMode>,
        opponentName: String,
        useLiquidGlass: Bool,
        skin: PieceSkin,
        palette: NeonPalette,
        onNewGame: @escaping () -> Void,
        onOnlinePlay: @escaping () -> Void,
        onSharePlay: @escaping () -> Void = {},
        onSelectDifficulty: @escaping (Int) -> Void = { _ in }
    ) {
        self.game = game
        self.blitzClock = game.blitzClock
        self._activeMode = activeMode
        self._selectedBoardSize = selectedBoardSize
        self._selectedGameMode = selectedGameMode
        self.opponentName = opponentName
        self.useLiquidGlass = useLiquidGlass
        self.skin = skin
        self.palette = palette
        self.onNewGame = onNewGame
        self.onOnlinePlay = onOnlinePlay
        self.onSharePlay = onSharePlay
        self.onSelectDifficulty = onSelectDifficulty
    }

    static func maxBoardSide(forDimension dimension: Int) -> CGFloat {
        #if os(tvOS)
        return dimension >= 8 ? 820 : 640
        #elseif os(visionOS)
        return dimension >= 8 ? 580 : 460
        #else
        return dimension >= 8 ? 500 : 390
        #endif
    }

    private var summaryMaxWidth: CGFloat {
        #if os(tvOS)
        return 680
        #else
        return 400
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
        let replayAnalysis: (actingToken: String, actualIndex: Int?, prediction: BoardPrediction)? = {
            guard let step = replayStep,
                  showReplayAnalysis,
                  step < max(game.replayBoards.count - 1, 0),
                  game.replayBoards.indices.contains(step) else {
                return nil
            }
            let actingToken = (step % 2 == 0) ? "X" : "O"
            let actualIndex = game.moveHistory.indices.contains(step) ? game.moveHistory[step] : nil
            let pred = PlacePrediction.analyze(
                board: game.replayBoards[step],
                boardSize: game.boardSize,
                gameMode: game.activeGameMode,
                currentToken: actingToken,
                includeMoveHint: true
            )
            return (actingToken, actualIndex, pred)
        }()
        let tutorialMove = isReviewing ? replayAnalysis?.prediction.bestMove : game.prediction.bestMove
        let visibleSet: Set<Int>? = (game.isFogOfWar && !game.isGameOver && !isReviewing)
            ? ChaosArenaState.visibleIndices(board: displayedBoard, dimension: game.boardSize.dimension, viewerToken: game.humanPiece)
            : nil

        ScrollView(showsIndicators: false) {
            VStack(spacing: tvSpacing) {
                quickControlBar

                if blitzClock.isEnabled && !game.isGameOver {
                    Label(
                        "Blitz · \(blitzClock.remainingSeconds)s",
                        systemImage: "timer"
                    )
                    .font(badgeFont)
                    .monospacedDigit()
                    .foregroundStyle(blitzClock.remainingSeconds <= 3 ? .red : .orange)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .liquidGlassStyle(cornerRadius: 999)
                }

                if activeMode == .online {
                    Label(
                        "You (\(game.humanPiece)) vs. \(opponentName) (\(opponentPiece))",
                        systemImage: "person.2.fill"
                    )
                    .font(badgeFont)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .liquidGlassStyle(cornerRadius: 999)
                } else if game.isTutorialMode && activeMode == .bot {
                    HStack(spacing: 8) {
                        Image(systemName: "graduationcap.fill")
                            .foregroundStyle(.green)
                        Text("Coach Active")
                        Button("Exit") {
                            game.isTutorialMode = false
                            game.updatePrediction()
                        }
                        .buttonStyle(.borderless)
                        .font(badgeFont)
                    }
                    .font(badgeFont)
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
                    palette: palette,
                    useLiquidGlass: useLiquidGlass,
                    maxWidth: summaryMaxWidth
                )

                GameStatus(
                    text: replayStep == nil ? (game.resultMessage ?? game.turnOwnerLabel) : "Reviewing Game",
                    subtitle: game.boardSize.subtitle + " · " + game.activeGameMode.rawValue,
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
                        .frame(maxWidth: summaryMaxWidth)
                }

                if let tutorialMove {
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(.yellow)
                        Text(tutorialMove.reason)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .liquidGlassStyle(cornerRadius: 14)
                    .frame(maxWidth: summaryMaxWidth)
                }

                BoardView(
                    board: displayedBoard,
                    boardSize: game.boardSize,
                    currentToken: game.currentToken,
                    botCandidateIndex: isBotThinking ? botCandidateIndex : nil,
                    recommendedIndex: tutorialMove?.bestIndex,
                    winningLine: isReviewing ? nil : game.winningLine,
                    shieldedCells: game.chaosState.shieldedCells,
                    ghostCells: game.chaosState.ghostCells,
                    visibleCells: visibleSet,
                    isGravityDrop: game.activeGameMode == .gravityDrop,
                    lastPlacedIndex: isReviewing
                        ? ((replayStep ?? 0) > 0 && game.moveHistory.indices.contains((replayStep ?? 1) - 1) ? game.moveHistory[(replayStep ?? 1) - 1] : nil)
                        : game.lastPlacedIndex,
                    lastDropRows: game.lastDropRows,
                    moveAnimationID: game.moveAnimationID,
                    isGameOver: game.isGameOver || isReviewing,
                    isBotTurn: isReviewing || (activeMode == .bot && game.currentToken == game.botPiece),
                    isOnlineOpponentTurn: isReviewing || (activeMode == .online && game.currentToken != game.humanPiece),
                    useLiquidGlass: useLiquidGlass,
                    skin: skin,
                    palette: palette,
                    selectCell: game.humanTapped
                )
                .frame(maxWidth: maxBoardSide, maxHeight: maxBoardSide)
                #if os(tvOS)
                .focusSection()
                #endif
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
                    replayControls(step: replayStep, moveCount: moveCount, analysis: replayAnalysis)
                        .frame(maxWidth: summaryMaxWidth)
                } else {
                    #if !os(visionOS)
                    actionControls
                    #else
                    if game.rematchQueue.isPending {
                        rematchBanner
                            .frame(maxWidth: summaryMaxWidth)
                    }
                    #endif
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        #if os(visionOS)
        .ornament(attachmentAnchor: .scene(.bottom)) {
            if !isReviewing {
                visionActionOrnament
            }
        }
        #endif
        .onChange(of: game.replayBoards.count) { _, count in
            if count == 0 {
                replayStep = nil
            }
        }
    }

    private var tvSpacing: CGFloat {
        #if os(tvOS)
        return 22
        #else
        return 14
        #endif
    }

    private var badgeFont: Font {
        #if os(tvOS)
        return .callout.weight(.semibold)
        #else
        return .caption.weight(.semibold)
        #endif
    }

    #if os(visionOS)
    private var visionActionOrnament: some View {
        HStack(spacing: 12) {
            Button {
                game.undoMove()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .disabled(!game.canUndo)

            Button(action: onNewGame) {
                Label("New Game", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)

            Button(action: onOnlinePlay) {
                Label("Online", systemImage: "antenna.radiowaves.left.and.right")
            }

            if game.isGameOver && !game.replayBoards.isEmpty {
                Button {
                    replayStep = 0
                } label: {
                    Label("Review", systemImage: "backward.end")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassBackgroundEffect(in: Capsule())
    }
    #endif

    private var chaosPowerUpBar: some View {
        let energy = game.chaosState.energy(for: game.currentToken)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Label("Energy \(energy)/6", systemImage: "bolt.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.yellow)
                    .monospacedDigit()

                ForEach(ChaosPowerUp.allCases) { p in
                    let isArmed = game.chaosState.armedPowerUp == p
                    let canAfford = energy >= p.cost
                    Button {
                        game.armPowerUp(p)
                    } label: {
                        Label("\(p.rawValue) (\(p.cost))", systemImage: p.symbol)
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(isArmed ? .yellow : .primary)
                    .disabled(!canAfford)
                }
            }
            if let armed = game.chaosState.armedPowerUp {
                Text(chaosHintText(for: armed))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            let opponent = game.currentToken == "X" ? "O" : "X"
            if game.chaosState.frozenToken == opponent {
                Label("\(opponent) is frozen — skips next energy gain", systemImage: "snowflake")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.blue)
            }
            let myGhostCount = game.chaosState.ghostCells.values.filter { $0 == game.currentToken }.count
            if myGhostCount > 0 {
                let ghostLabel = myGhostCount == 1 ? "1 ghost decoy active" : "\(myGhostCount) ghost decoys active"
                Label(ghostLabel, systemImage: "eye.slash.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.purple)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlassStyle(cornerRadius: 16)
    }

    private func chaosHintText(for powerUp: ChaosPowerUp) -> String {
        switch powerUp {
        case .recall: return "Tap anywhere to recall your last piece — you get a free replay."
        case .freeze: return "Tap any cell to freeze your opponent — they skip their next energy gain."
        case .ghost:  return "Tap an empty cell to place a ghost decoy — it blocks that cell for one round."
        default:      return "Tap a tile to unleash \(powerUp.rawValue): \(powerUp.description)"
        }
    }

    private var quickControlBar: some View {
        let difficultyNames: [(Int, String)] = [
            (1, "Easy"),
            (2, "Normal"),
            (3, "Medium"),
            (4, "Hard"),
            (5, "Super Hard")
        ]
        let currentDiffName = difficultyNames.first(where: { $0.0 == game.botLevel })?.1 ?? "Normal"

        return HStack(spacing: 10) {
            if activeMode != .online {
                Menu {
                    Menu {
                        ForEach(difficultyNames, id: \.0) { level, name in
                            Button {
                                activeMode = .bot
                                onSelectDifficulty(level)
                            } label: {
                                if activeMode == .bot && game.botLevel == level {
                                    Label(name, systemImage: "checkmark")
                                } else {
                                    Text(name)
                                }
                            }
                        }
                    } label: {
                        Label("Bot", systemImage: activeMode == .bot ? "checkmark" : "cpu")
                    }

                    Button {
                        activeMode = .localPassAndPlay
                    } label: {
                        Label("2P Local", systemImage: activeMode == .localPassAndPlay ? "checkmark" : "person.2")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: activeMode == .bot ? "cpu" : "person.2")
                        Text(activeMode == .bot ? "Bot · \(currentDiffName)" : "2P Local")
                    }
                    .font(badgeFont)
                    .foregroundStyle(.primary)
                }
                .liquidGlassButtonStyle(isProminent: false)
            }
        }
    }

    private func replayControls(
        step: Int,
        moveCount: Int,
        analysis: (actingToken: String, actualIndex: Int?, prediction: BoardPrediction)?
    ) -> some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    replayStep = max(0, step - 1)
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .disabled(step == 0)

                Spacer()

                Text("Move \(step) of \(moveCount)")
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

            Toggle(isOn: $showReplayAnalysis) {
                Label("Best Move & Mistake Finder", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.medium))
            }
            #if !os(tvOS)
            .toggleStyle(.switch)
            #endif

            if let analysis {
                let n = game.boardSize.dimension
                let formatCoord: (Int) -> String = { idx in
                    "R\(idx / n + 1)C\(idx % n + 1)"
                }

                VStack(alignment: .leading, spacing: 6) {
                    if let best = analysis.prediction.bestMove {
                        let playedDifferent = (analysis.actualIndex != nil && analysis.actualIndex != best.bestIndex)
                        HStack(spacing: 6) {
                            Image(systemName: playedDifferent ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                                .foregroundStyle(playedDifferent ? .orange : .green)
                            Text(playedDifferent
                                 ? "\(analysis.actingToken) played \(formatCoord(analysis.actualIndex ?? 0)) — best was \(formatCoord(best.bestIndex))"
                                 : "\(analysis.actingToken) found the best move (\(formatCoord(best.bestIndex)))")
                                .font(.caption.weight(.semibold))
                        }
                        Text(best.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if analysis.prediction.isInevitableTie {
                        Label("Draw locked in from this position with optimal play.", systemImage: "equal.circle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Label("All open moves evaluate evenly from here.", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if step == moveCount && moveCount > 0 {
                Text("Final board state — step backward to inspect earlier moves.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Done Reviewing") {
                replayStep = nil
            }
            .liquidGlassButtonStyle(isProminent: true)
        }
        .padding(16)
        .liquidGlassStyle(cornerRadius: 20)
    }

    private var rematchBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .foregroundStyle(.yellow)
            Text("Rematch #\(game.rematchQueue.matchCount + 1)")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button("Rematch") {
                game.rematchQueue.accept()
                onNewGame()
            }
            .liquidGlassButtonStyle(isProminent: true)

            Button {
                game.rematchQueue.decline()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Decline rematch")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlassStyle(cornerRadius: 16)
    }

    private var actionControls: some View {
        VStack(spacing: 12) {
            GlassActionContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        game.undoMove()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                            .frame(minWidth: 100)
                    }
                    .liquidGlassButtonStyle(isProminent: false)
                    .disabled(!game.canUndo)

                    Button(action: onNewGame) {
                        Label("New Game", systemImage: "arrow.clockwise")
                            .frame(minWidth: 128)
                    }
                    .liquidGlassButtonStyle(isProminent: true)
                }
            }

            GlassActionContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button(action: onOnlinePlay) {
                        Label("Play Online", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    .liquidGlassButtonStyle(isProminent: false)

                    #if canImport(GroupActivities)
                    if #available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *) {
                        Button(action: onSharePlay) {
                            Label("FaceTime", systemImage: "shareplay")
                        }
                        .liquidGlassButtonStyle(isProminent: false)
                    }
                    #endif

                    if game.isGameOver && !game.replayBoards.isEmpty {
                        Button {
                            replayStep = 0
                        } label: {
                            Label("Review", systemImage: "backward.end")
                        }
                        .liquidGlassButtonStyle(isProminent: false)
                    }
                }
            }

            if game.rematchQueue.isPending {
                rematchBanner
                    .frame(maxWidth: summaryMaxWidth)
            }
        }
        .controlSize(.large)
        #if os(tvOS)
        .focusSection()
        #endif
    }
}

private struct ScoreSummary: View {
    let scoreX: Int
    let scoreO: Int
    let draws: Int
    let activeToken: String?
    let skin: PieceSkin
    let palette: NeonPalette
    let useLiquidGlass: Bool
    var maxWidth: CGFloat = 400

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        HStack(spacing: 8) {
            ScoreBadge(
                title: "Player X",
                symbol: skin.xSymbol,
                value: scoreX,
                color: palette.xColor,
                isActive: activeToken == "X"
            )
            ScoreBadge(
                title: "Draws",
                symbol: "equal",
                value: draws,
                color: .secondary,
                isActive: false
            )
            ScoreBadge(
                title: "Player O",
                symbol: skin.oSymbol,
                value: scoreO,
                color: palette.oColor,
                isActive: activeToken == "O"
            )
        }
        .frame(maxWidth: maxWidth)
        .padding(8)
        .appleBoardGlass(enabled: useLiquidGlass, in: shape)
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
                    .font(labelFont)
                    .foregroundStyle(color)
                Text(title)
                    .font(labelFont)
                    .foregroundStyle(.primary.opacity(0.9))
            }

            Text(value, format: .number)
                .font(valueFont)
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
                .strokeBorder(isActive ? color.opacity(0.42) : Color.clear, lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.25), value: isActive)
    }

    private var labelFont: Font {
        #if os(tvOS)
        return .callout.weight(.semibold)
        #else
        return .caption.weight(.semibold)
        #endif
    }

    private var valueFont: Font {
        #if os(tvOS)
        return .largeTitle.weight(.bold)
        #else
        return .title2.weight(.bold)
        #endif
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
                    .font(titleFont)
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .liquidGlassStyle(cornerRadius: 999)

            Text(subtitle)
                .font(subtitleFont)
                .foregroundStyle(.secondary)
        }
        .animation(.default, value: text)
    }

    private var titleFont: Font {
        #if os(tvOS)
        return .title3.weight(.semibold)
        #else
        return .headline.weight(.semibold)
        #endif
    }

    private var subtitleFont: Font {
        #if os(tvOS)
        return .callout.weight(.medium)
        #else
        return .caption.weight(.medium)
        #endif
    }
}

// ============================================================================
// MARK: - 3. Shared Native Form Options & Score Views
// ============================================================================
private struct GameOptionsView: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    @ObservedObject var soundManager = SoundAndHaptics.shared
    @Binding var activeMode: MatchMode
    @Binding var selectedGameMode: GameMode
    @Binding var selectedBoardSize: BoardSize
    @Binding var difficulty: Int
    @Binding var appearance: Int
    @Binding var storedGlassModeRaw: String
    @Binding var useLiquidGlass: Bool
    @Binding var selectedSkinRaw: String
    @Binding var selectedPaletteRaw: String
    let onlineAvailable: Bool
    let onOnlinePlay: () -> Void
    let onOpenTutorial: () -> Void

    init(
        game: GameViewModel,
        activeMode: Binding<MatchMode>,
        selectedGameMode: Binding<GameMode>,
        selectedBoardSize: Binding<BoardSize>,
        difficulty: Binding<Int>,
        appearance: Binding<Int>,
        storedGlassModeRaw: Binding<String>,
        useLiquidGlass: Binding<Bool>,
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
        self._appearance = appearance
        self._storedGlassModeRaw = storedGlassModeRaw
        self._useLiquidGlass = useLiquidGlass
        self._selectedSkinRaw = selectedSkinRaw
        self._selectedPaletteRaw = selectedPaletteRaw
        self.onlineAvailable = onlineAvailable
        self.onOnlinePlay = onOnlinePlay
        self.onOpenTutorial = onOpenTutorial
    }

    private let difficultyNames = ["Easy", "Normal", "Medium", "Hard", "Super Hard"]

    var body: some View {
        Form {
            Section("Players") {
                Picker("Match Type", selection: $activeMode) {
                    Text("Play Bot").tag(MatchMode.bot)
                    Text("Two Players").tag(MatchMode.localPassAndPlay)
                }
                #if !os(tvOS)
                .pickerStyle(.segmented)
                #endif

                Button(action: onOnlinePlay) {
                    Label("Play Online via Game Center", systemImage: "antenna.radiowaves.left.and.right")
                }
                .disabled(!onlineAvailable)
            }

            Section("Arena & Modifiers") {
                Picker("Grid Size", selection: $selectedBoardSize) {
                    ForEach(BoardSize.allCases) { size in
                        Text(size.subtitle).tag(size)
                    }
                }

                Picker("Ruleset", selection: $selectedGameMode) {
                    ForEach(GameMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }

                Toggle(isOn: $game.isChaosMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Chaos Power-Ups")
                        Text("Earn energy each turn for Shield, Swap, and 2×2 Bomb.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $game.isFogOfWar) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fog of War")
                        Text("Hides distant cells until you scout near them.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $blitzClock.isEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Blitz Turn Clock (10s)")
                        Text("Lose the round if your turn timer hits zero.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Appearance & Audio") {
                Picker("Theme", selection: $appearance) {
                    Text("System").tag(0)
                    Text("Light").tag(1)
                    Text("Dark").tag(2)
                }

                Picker("Piece Icons", selection: $selectedSkinRaw) {
                    ForEach(PieceSkin.allCases) { skin in
                        Text(skin.rawValue).tag(skin.rawValue)
                    }
                }

                Picker("Palette", selection: $selectedPaletteRaw) {
                    ForEach(NeonPalette.allCases) { palette in
                        Text(palette.rawValue).tag(palette.rawValue)
                    }
                }

                if GlassCapability.isNativeLiquidGlassAvailable {
                    Picker("Material Style", selection: $storedGlassModeRaw) {
                        ForEach(LiquidGlassMode.availableModes) { mode in
                            Text(mode.rawValue).tag(mode.rawValue)
                        }
                    }

                    Toggle("Glass Surfaces", isOn: $useLiquidGlass)
                }

                Toggle("Sound Effects", isOn: $soundManager.isSoundEnabled)
                Toggle("Haptics", isOn: $soundManager.isHapticsEnabled)
            }

            if activeMode == .bot {
                Section("AI & Tutorial Coaching") {
                    Picker("Difficulty", selection: $difficulty) {
                        ForEach(1..<6) { level in
                            Text(difficultyNames[level - 1]).tag(level)
                        }
                    }
                    #if !os(tvOS)
                    .pickerStyle(.segmented)
                    #endif

                    Toggle(isOn: Binding(
                        get: { game.isTutorialMode },
                        set: { enabled in
                            game.isTutorialMode = enabled
                            game.updatePrediction()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tutorial Move Hints")
                            Text("Highlights optimal plays during live bot matches.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button(action: onOpenTutorial) {
                        Label("Open 5-Lesson Interactive Tutorial", systemImage: "graduationcap.fill")
                    }
                }
            }
        }
        #if !os(tvOS)
        .formStyle(.grouped)
        #endif
    }
}

private struct ScoreView: View {
    let scoreX: Int
    let scoreO: Int
    let draws: Int
    let winStreak: Int
    let skin: PieceSkin
    let palette: NeonPalette
    let isGameCenterAvailable: Bool
    let onShowLeaderboard: () -> Void
    let onShowRatingLeaderboard: () -> Void
    let ratingStore: RatingStore
    let onReset: () -> Void

    var body: some View {
        Form {
            Section("Session") {
                HStack(spacing: 12) {
                    SessionStatColumn(title: "Player X", value: scoreX, symbol: skin.xSymbol, color: palette.xColor)
                    Divider()
                    SessionStatColumn(title: "Draws", value: draws, symbol: "equal", color: .secondary)
                    Divider()
                    SessionStatColumn(title: "Player O", value: scoreO, symbol: skin.oSymbol, color: palette.oColor)
                }
                .padding(.vertical, 6)
            }

            Section("Current Streak") {
                LabeledContent {
                    Text(winStreak, format: .number)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(winStreak == 1 ? "Win in a Row" : "Wins in a Row")
                            Text("Beat Bot and online rivals to climb Game Center.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section("Local Glicko Rating") {
                RatingView(
                    store: ratingStore,
                    isGameCenterAvailable: isGameCenterAvailable,
                    onShowRatingLeaderboard: onShowRatingLeaderboard
                )
            }

            Section("Game Center & Data") {
                Button(action: onShowLeaderboard) {
                    Label("View Global Leaderboard", systemImage: "trophy.fill")
                }
                .disabled(!isGameCenterAvailable)

                if !isGameCenterAvailable {
                    Text("Sign in to Game Center to view rankings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button(role: .destructive, action: onReset) {
                    Label("Reset Session Scores", systemImage: "trash")
                }
            }
        }
        #if !os(tvOS)
        .formStyle(.grouped)
        #endif
    }
}

private struct SessionStatColumn: View {
    let title: String
    let value: Int
    let symbol: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.headline.weight(.semibold))
                .foregroundStyle(color)

            Text(value, format: .number)
                .font(.system(.title, design: .rounded).weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())

            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// ============================================================================
// MARK: - 4. Shared BoardView & BoardCell (Laser Victory Beam + Skins)
// ============================================================================
struct BoardView: View {
    let board: [String]
    let boardSize: BoardSize
    let currentToken: String
    let botCandidateIndex: Int?
    let recommendedIndex: Int?
    let winningLine: [Int]?
    var shieldedCells: Set<Int> = Set()
    var ghostCells: [Int: String] = [:]
    var visibleCells: Set<Int>? = nil
    let isGravityDrop: Bool
    let lastPlacedIndex: Int?
    let lastDropRows: Int
    let moveAnimationID: Int
    let isGameOver: Bool
    let isBotTurn: Bool
    let isOnlineOpponentTurn: Bool
    let useLiquidGlass: Bool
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
                            isGhost: ghostCells[index] != nil,
                            isGravityDrop: isGravityDrop,
                            isLastPlaced: lastPlacedIndex == index,
                            lastDropRows: lastDropRows,
                            moveAnimationID: moveAnimationID,
                            isDisabled: cellDisabled,
                            useLiquidGlass: useLiquidGlass,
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
            .appleBoardGlass(enabled: useLiquidGlass && n <= 8, in: trayShape)
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tic Tac Toe board")
    }
}

private struct BoardCellButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused
    let cornerRadius: CGFloat
    let accentColor: Color

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        configuration.label
            #if os(tvOS)
            .overlay(
                shape.strokeBorder(
                    isFocused ? accentColor : Color.clear,
                    lineWidth: isFocused ? 4 : 0
                )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : (isFocused ? 1.05 : 1.0))
            .shadow(color: isFocused ? accentColor.opacity(0.35) : .clear, radius: isFocused ? 16 : 0, x: 0, y: isFocused ? 8 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isFocused)
            #else
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.8), value: configuration.isPressed)
            #endif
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
    let isGhost: Bool
    let isGravityDrop: Bool
    let isLastPlaced: Bool
    let lastDropRows: Int
    let moveAnimationID: Int
    let isDisabled: Bool
    let useLiquidGlass: Bool
    let skin: PieceSkin
    let palette: NeonPalette
    let action: () -> Void

    @State private var isHovering = false

    private var cellRadius: CGFloat {
        #if os(tvOS)
        return max(8, min(26, cellSide * 0.20))
        #else
        return max(5, min(18, cellSide * 0.22))
        #endif
    }

    private var glyphFontSize: CGFloat {
        #if os(tvOS)
        return max(16, min(110, cellSide * 0.54))
        #elseif os(visionOS)
        return max(12, min(68, cellSide * 0.54))
        #else
        return max(11, min(52, cellSide * 0.54))
        #endif
    }

    private func tokenColor(_ token: String) -> Color {
        token == "X" ? palette.xColor : palette.oColor
    }

    var body: some View {
        Button(action: action) {
            cellContent
        }
        .buttonStyle(BoardCellButtonStyle(cornerRadius: cellRadius, accentColor: tokenColor(currentToken)))
        .disabled(isDisabled)
        #if os(visionOS)
        .hoverEffect()
        #elseif !os(tvOS)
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
                    enabled: useLiquidGlass && dimension <= 8,
                    in: cellShape,
                    tint: activeTintColor,
                    interactive: !isDisabled && dimension <= 5
                )
                .overlay(
                    cellShape
                        .strokeBorder(
                            borderColor,
                            lineWidth: (isWinningCell || isRecommendedMove || isShielded || isGhost) ? 2 : 0.75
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
            } else if isGhost {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: glyphFontSize * 0.55))
                    .foregroundStyle(.purple.opacity(0.55))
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
        .scaleEffect(isHighlighted && dimension <= 5 ? 1.015 : 1.0)
        .animation(GameAnimations.piecePlaceSpring, value: piece)
        .animation(GameAnimations.cellHoverEase, value: isHovering)
        .animation(GameAnimations.botScanEase, value: isBotConsidering)
    }

    @ViewBuilder
    private var pieceGlyph: some View {
        if !piece.isEmpty {
            Image(systemName: skin.symbol(for: piece))
                .font(.system(size: glyphFontSize, weight: .bold, design: .rounded))
                .foregroundStyle(tokenColor(piece))
                .transition(.scale(scale: 0.76).combined(with: .opacity))
        } else if isRecommendedMove {
            Image(systemName: "sparkles")
                .font(.system(size: glyphFontSize * 0.65, weight: .semibold, design: .rounded))
                .foregroundStyle(.green.opacity(0.85))
        } else if isHovering, let previewToken {
            Image(systemName: skin.symbol(for: previewToken))
                .font(.system(size: glyphFontSize * 0.9, weight: .semibold, design: .rounded))
                .foregroundStyle(tokenColor(previewToken).opacity(0.24))
        } else if isBotConsidering {
            Image(systemName: skin.symbol(for: currentToken))
                .font(.system(size: glyphFontSize * 0.9, weight: .semibold, design: .rounded))
                .foregroundStyle(tokenColor(currentToken).opacity(0.28))
        }
    }

    private var activeTintColor: Color? {
        if isWinningCell, !piece.isEmpty { return tokenColor(piece) }
        if isShielded { return .cyan }
        if isGhost { return .purple }
        if isRecommendedMove { return .green }
        if isHovering, let previewToken { return tokenColor(previewToken) }
        if isBotConsidering { return tokenColor(currentToken) }
        return nil
    }

    private var borderColor: Color {
        if isWinningCell, !piece.isEmpty { return tokenColor(piece).opacity(0.85) }
        if isShielded { return .cyan.opacity(0.80) }
        if isGhost { return .purple.opacity(0.75) }
        if isRecommendedMove { return .green.opacity(0.85) }
        if isHovering, let previewToken { return tokenColor(previewToken).opacity(0.35) }
        if isBotConsidering { return tokenColor(currentToken).opacity(0.40) }
        return .primary.opacity(0.10)
    }

    private var cellDescription: String {
        let row = index / dimension + 1
        let column = index % dimension + 1
        let status = isFogged ? "fogged" : (piece.isEmpty ? "empty" : piece)
        return "Row \(row), column \(column), \(status)"
    }
}
#endif // !os(watchOS)

// ============================================================================
// MARK: - 5. Apple Watch (watchOS) — Compact Native TabView Studio
//         Scope: 3×3 and 4×4 grids ONLY (BoardSize.watchSizes).
// ============================================================================
#if os(watchOS)

private enum WatchStudioTab: Hashable {
    case play
    case online
    case dailyPuzzle
    case options
}

struct ContentView: View {
    @EnvironmentObject private var gameManager: OnlineGameManager
    @StateObject private var game: GameViewModel
    @StateObject private var difficultyManager = BotDifficultyManager()
    @State private var selectedTab: WatchStudioTab = .play
    @State private var didSetup = false

    @AppStorage("selectedPieceSkin") private var selectedPieceSkinRaw = PieceSkin.classic.rawValue
    @AppStorage("selectedNeonPalette") private var selectedNeonPaletteRaw = NeonPalette.crimsonCobalt.rawValue

    @ObservedObject private var soundManager = SoundAndHaptics.shared
    @ObservedObject private var blitzClock: BlitzClockManager

    private var activeSkin: PieceSkin {
        PieceSkin(rawValue: selectedPieceSkinRaw) ?? .classic
    }

    private var activePalette: NeonPalette {
        NeonPalette(fromStoredRaw: selectedNeonPaletteRaw)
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
                .navigationTitle("NEO-GRID")
            }
            .tabItem { Label("Play", systemImage: "gamecontroller.fill") }
            .tag(WatchStudioTab.play)

            NavigationStack {
                ScrollView(showsIndicators: false) {
                    WatchOnlineView(
                        game: game,
                        gameManager: gameManager,
                        skin: activeSkin,
                        palette: activePalette,
                        onMatchReady: activateWatchOnlineMatch,
                        onLeaveMatch: endWatchOnlineMatch
                    )
                }
                .navigationTitle("Online")
            }
            .tabItem { Label("Online", systemImage: "antenna.radiowaves.left.and.right") }
            .tag(WatchStudioTab.online)

            NavigationStack {
                ScrollView(showsIndicators: false) {
                    WatchDailyPuzzleView()
                }
                .navigationTitle("Daily Puzzle")
            }
            .tabItem { Label("Puzzle", systemImage: "calendar.badge.clock") }
            .tag(WatchStudioTab.dailyPuzzle)

            NavigationStack {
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
                .navigationTitle("Options")
            }
            .tabItem { Label("Options", systemImage: "slider.horizontal.3") }
            .tag(WatchStudioTab.options)
        }
        .alert("Opponent Disconnected", isPresented: $game.opponentDisconnected) {
            Button("OK", action: endWatchOnlineMatch)
        } message: {
            Text("Your opponent left the game.")
        }
        .onAppear(perform: setupWatchGame)
        .onChange(of: gameManager.currentMatch == nil) { _, isNil in
            if !isNil {
                selectedTab = .online
                game.matchMode = .online
                game.isTutorialMode = false
                if let isFirst = gameManager.pendingIsFirst {
                    activateWatchOnlineMatch(isFirst: isFirst)
                }
            }
        }
    }

    private func setupWatchGame() {
        game.onlineManager = gameManager
        setupWatchOnlineListeners()

        guard !didSetup else { return }
        didSetup = true

        if !BoardSize.watchSizes.contains(game.boardSize) {
            game.boardSize = .three
        }

        if gameManager.currentMatch != nil {
            selectedTab = .online
            game.matchMode = .online
            game.isTutorialMode = false
            if let isFirst = gameManager.pendingIsFirst {
                activateWatchOnlineMatch(isFirst: isFirst)
            }
        } else {
            game.matchMode = .bot
            game.activeGameMode = .classic
            game.botLevel = difficultyManager.selectedLevel
            game.startNewGame()
        }
    }

    private func setupWatchOnlineListeners() {
        gameManager.onMoveReceived = { index in
            game.receiveOnlineMove(index: index)
        }
        gameManager.onMatchStarted = { isFirst in
            activateWatchOnlineMatch(isFirst: isFirst)
        }
        gameManager.onOpponentDisconnected = {
            game.opponentDisconnected = true
        }
        gameManager.onResetReceived = {
            game.startNewGame(keepPiece: true)
        }
        gameManager.onBoardConfigReceived = { sizeRaw, modeRaw in
            if let size = BoardSize.allCases.first(where: { $0.dimension == sizeRaw }),
               BoardSize.watchSizes.contains(size) {
                game.boardSize = size
            }
            if let mode = GameMode(rawValue: modeRaw) {
                game.activeGameMode = mode
            }
            game.startNewGame(keepPiece: true)
        }
    }

    private func activateWatchOnlineMatch(isFirst: Bool) {
        selectedTab = .online
        game.matchMode = .online
        game.isTutorialMode = false
        if !BoardSize.watchSizes.contains(game.boardSize) {
            game.boardSize = .three
        }
        game.humanPiece = isFirst ? "X" : "O"
        game.currentToken = "X"
        game.startNewGame(keepPiece: true)
    }

    private func endWatchOnlineMatch() {
        gameManager.disconnectCurrentMatch()
        game.opponentDisconnected = false
        if !BoardSize.watchSizes.contains(game.boardSize) {
            game.boardSize = .three
        }
        game.matchMode = .bot
        game.startNewGame()
    }
}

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

            Button(action: onNewGame) {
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
                Text("X \(game.scoreX)")
                    .foregroundStyle(palette.xColor)
                Spacer()
                Text("D \(game.drawCount)")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("O \(game.scoreO)")
                    .foregroundStyle(palette.oColor)
            }
            .font(.caption2.weight(.semibold))
            .monospacedDigit()

            Text(game.resultMessage ?? game.turnOwnerLabel)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)

            if blitzClock.isEnabled && !game.isGameOver {
                Label(
                    "Blitz \(blitzClock.remainingSeconds)s",
                    systemImage: blitzClock.remainingSeconds <= 3 ? "exclamationmark.triangle.fill" : "timer"
                )
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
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
                        .font(.caption2.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(game.boardSize == size ? .accentColor : .secondary)
            }
        }
    }

    private var chaosPowerUps: some View {
        let energy = game.chaosState.energy(for: game.currentToken)
        return VStack(spacing: 4) {
            HStack {
                Label("Energy \(energy)/6", systemImage: "bolt.fill")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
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
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(isArmed ? .yellow : .secondary)
                    .disabled(!canAfford)
                }
            }
            if let armed = game.chaosState.armedPowerUp {
                Text("\(armed.rawValue) armed — tap a tile.")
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
        let isGhost = game.chaosState.ghostCells[idx] != nil
        let cellShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let activeTint: Color? = (isWinning && !token.isEmpty) ? (token == "X" ? palette.xColor : palette.oColor) : nil
        let borderColor: Color = {
            if isWinning, !token.isEmpty { return token == "X" ? palette.xColor : palette.oColor }
            if isShielded { return .cyan.opacity(0.8) }
            if isGhost { return .purple.opacity(0.75) }
            return .primary.opacity(0.12)
        }()

        return Button {
            game.humanTapped(idx)
        } label: {
            ZStack {
                cellShape
                    .fill(activeTint?.opacity(0.22) ?? Color.secondary.opacity(0.18))
                    .overlay(
                        cellShape
                            .strokeBorder(borderColor, lineWidth: isWinning || isShielded || isGhost ? 2 : 0.75)
                    )

                if isFogged {
                    Image(systemName: "cloud.fog.fill")
                        .font(.system(size: n == 3 ? 12 : 9))
                        .foregroundStyle(.secondary.opacity(0.4))
                } else if isGhost {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: n == 3 ? 12 : 9))
                        .foregroundStyle(.purple.opacity(0.55))
                } else if !token.isEmpty {
                    Image(systemName: skin.symbol(for: token))
                        .font(.system(size: n == 3 ? 17 : 12, weight: .bold, design: .rounded))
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

private struct WatchOptionsTab: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var blitzClock: BlitzClockManager
    @ObservedObject var soundManager: SoundAndHaptics
    @ObservedObject var difficultyManager: BotDifficultyManager
    @Binding var selectedSkinRaw: String
    @Binding var selectedPaletteRaw: String
    let onResetScores: () -> Void
    let onDifficultyChange: (Int) -> Void

    private let difficultyNames = ["Easy", "Normal", "Medium", "Hard", "Super Hard"]

    var body: some View {
        Form {
            Section("Modes") {
                Toggle("Chaos Power-Ups", isOn: $game.isChaosMode)
                    .onChange(of: game.isChaosMode) { _, _ in
                        game.startNewGame(keepPiece: true)
                    }

                Toggle("Fog of War", isOn: $game.isFogOfWar)
                Toggle("Blitz Clock (10s)", isOn: $blitzClock.isEnabled)
            }

            Section("Audio & Haptics") {
                Toggle("Sound Effects", isOn: $soundManager.isSoundEnabled)
                Toggle("Haptics", isOn: $soundManager.isHapticsEnabled)
            }

            Section("Customization") {
                Picker("Piece Skin", selection: $selectedSkinRaw) {
                    ForEach(PieceSkin.allCases) { skin in
                        Text(skin.rawValue).tag(skin.rawValue)
                    }
                }

                Picker("Palette", selection: $selectedPaletteRaw) {
                    ForEach(NeonPalette.allCases) { palette in
                        Text(palette.rawValue).tag(palette.rawValue)
                    }
                }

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

                Picker("Bot Level", selection: Binding(
                    get: { difficultyManager.selectedLevel },
                    set: { onDifficultyChange($0) }
                )) {
                    ForEach(1...5, id: \.self) { level in
                        Text(difficultyNames[level - 1]).tag(level)
                    }
                }
            }

            Section {
                Button(role: .destructive, action: onResetScores) {
                    Label("Reset Scores", systemImage: "trash")
                }
            }
        }
    }
}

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
                Label("\(dailyStreak)d Streak", systemImage: "flame.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                Spacer()
            }

            VStack(spacing: 3) {
                Text(todaysPuzzle.title)
                    .font(.caption2.weight(.semibold))
                Text(todaysPuzzle.objective)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<9) { idx in
                    puzzleCell(idx)
                }
            }

            if let feedbackMessage {
                Text(feedbackMessage)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isSolved ? .green : .orange)
                    .multilineTextAlignment(.center)
            }

            Button(action: loadPuzzle) {
                Label("Reset Puzzle", systemImage: "arrow.clockwise")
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
                feedbackMessage = "Solved! \(todaysPuzzle.explanation)"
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
            let cellShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            ZStack {
                cellShape
                    .fill(isWinningMove ? Color.green.opacity(0.22) : Color.secondary.opacity(0.18))
                    .overlay(
                        cellShape
                            .strokeBorder(isWinningMove ? Color.green : Color.primary.opacity(0.12), lineWidth: isWinningMove ? 2 : 0.75)
                    )
                if !token.isEmpty {
                    Image(systemName: token == "X" ? "xmark" : "circle")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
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
#endif

#Preview {
    ContentView()
        .environmentObject(OnlineGameManager())
}
