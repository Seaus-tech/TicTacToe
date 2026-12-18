import SwiftUI
import GameKit

// ============================================================================
// MARK: - 1. iOS, iPadOS & macOS (Unified NEO-GRID Studio)
// ============================================================================
#if os(iOS) || os(macOS)

private enum AppSection: Hashable {
    case play
    case ultimate
    case dailyPuzzle
    case campaign
    case tournament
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
    @State private var selectedSection: AppSection? = .play
    @State private var showWhatsNew = false
    @State private var showHowToPlay = false
    @State private var showTutorial = false
    @State private var showPiecePicker = false

    @AppStorage("appAppearance") private var appearance = 0
    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true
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
                useLiquidGlass: useLiquidGlass,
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
                useLiquidGlass: $useLiquidGlass,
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
private func title(for section: AppSection) -> String {
switch section {
case .play: "NEO-GRID"
case .ultimate: "Ultimate 9×9"
case .dailyPuzzle: "Daily Puzzle"
case .campaign: "Boss Campaign"
case .tournament: "Tournament"
case .options: "Game Options"
case .score: "Score"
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
}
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
@State private var replayStep: Int?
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
onOnlinePlay: @escaping () -> Void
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
let maxBoardSide: CGFloat = game.boardSize.dimension >= 8 ? 500 : 390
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
palette: palette,
useLiquidGlass: useLiquidGlass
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
useLiquidGlass: useLiquidGlass,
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
ForEach(ChaosPowerUp.allCases) { p in
let isArmed = game.chaosState.armedPowerUp == p
let canAfford = energy >= p.cost
Button {
game.armPowerUp(p)
} label: {
HStack(spacing: 4) {
Image(systemName: p.symbol)
Text(p.rawValue + " (" + String(p.cost) + ")")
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
let dim = String(selectedBoardSize.dimension)
let gridText = dim + "×" + dim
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
Slider(
value: Binding(
get: { Double(replayStep ?? 0) },
set: { replayStep = Int($0.rounded()) }
),
in: 0...Double(max(moveCount, 1)),
step: 1
)
.disabled(moveCount == 0)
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
}
.controlSize(.large)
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
// ============================================================================
// MARK: - 2. Redesigned NEO-GRID Game Options & Score Views
// ============================================================================
private struct GameOptionsView: View {
@ObservedObject var game: GameViewModel
@ObservedObject var blitzClock: BlitzClockManager
@ObservedObject var soundManager = SoundAndHaptics.shared
@Binding var activeMode: MatchMode
@Binding var selectedGameMode: GameMode
@Binding var selectedBoardSize: BoardSize
@Binding var difficulty: Int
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
self._useLiquidGlass = useLiquidGlass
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
Toggle("Synthesized Sound Effects", isOn: $soundManager.isSoundEnabled)
.fontWeight(.semibold)
Toggle("Tactile Haptics", isOn: $soundManager.isHapticsEnabled)
.fontWeight(.semibold)
if GlassCapability.isNativeLiquidGlassAvailable {
Toggle("Liquid Glass Surfaces", isOn: $useLiquidGlass)
.fontWeight(.semibold)
}
}
if activeMode == .bot {
NeoGridSectionCard(title: "AI & TUTORIAL COACHING", icon: "cpu.fill", accent: .green) {
Picker("Difficulty", selection: $difficulty) {
ForEach(1..<6) { level in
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
#endif
// ============================================================================
// MARK: - 3. Shared BoardView & BoardCell (With Laser Victory Beam + Skins)
// ============================================================================
#if !os(watchOS)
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
ForEach(0..<count) { index in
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
.appleBoardGlass(enabled: useLiquidGlass, in: trayShape)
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
let useLiquidGlass: Bool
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
.onHover { hovering in
isHovering = hovering
}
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
lineWidth: (isWinningCell || isRecommendedMove || isShielded) ? 2 : (useLiquidGlass && dimension <= 8 ? 0 : 1)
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
#endif
// ============================================================================
// MARK: - 4. Apple Watch (watchOS)
// ============================================================================
#if os(watchOS)
struct ContentView: View {
@StateObject private var game = GameViewModel()
@StateObject private var difficultyManager = BotDifficultyManager()
var body: some View {
NavigationStack {
VStack(spacing: 6) {
HStack {
Text("X: " + String(game.scoreX))
.foregroundStyle(ApplePieceTheme.xColor)
Spacer()
Text(game.resultMessage ?? game.turnOwnerLabel)
.lineLimit(1)
.minimumScaleFactor(0.75)
Spacer()
Text("O: " + String(game.scoreO))
.foregroundStyle(ApplePieceTheme.oColor)
}
.font(.caption2.weight(.bold))
let n = game.boardSize.dimension
let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: n)
LazyVGrid(columns: cols, spacing: 4) {
ForEach(0..<(n * n)) { idx in
let token = game.board.indices.contains(idx) ? game.board[idx] : ""
Button {
game.humanTapped(idx)
} label: {
ZStack {
RoundedRectangle(cornerRadius: 8, style: .continuous)
.fill(.ultraThinMaterial)
if !token.isEmpty {
Image(systemName: token == "X" ? "xmark" : "circle")
.font(.system(size: n == 3 ? 18 : 13, weight: .heavy))
.foregroundStyle(ApplePieceTheme.gradient(for: token))
}
}
.aspectRatio(1, contentMode: .fit)
}
.buttonStyle(.plain)
}
}
HStack(spacing: 8) {
Button("New") {
game.startNewGame(keepPiece: true)
}
.buttonStyle(.borderedProminent)
.controlSize(.mini)
Picker("Grid", selection: $game.boardSize) {
    Text("3×3").tag(BoardSize.three)
    Text("4×4").tag(BoardSize.four)
    Text("5×5").tag(BoardSize.five)
}
.labelsHidden()
.controlSize(.mini)
.onChange(of: game.boardSize) { _, _ in
    game.startNewGame(keepPiece: true)
}
}
}
.padding(.horizontal, 4)
.navigationTitle("NEO-GRID")
}
.onAppear {
game.matchMode = .bot
game.botLevel = difficultyManager.selectedLevel
game.startNewGame()
}
}
}
#endif
// ============================================================================
// MARK: - 5. Apple TV (tvOS)
// ============================================================================
#if os(tvOS)
struct ContentView: View {
@EnvironmentObject private var gameManager: OnlineGameManager
@StateObject private var game = GameViewModel()
@StateObject private var difficultyManager = BotDifficultyManager()
var body: some View {
HStack(spacing: 48) {
VStack(alignment: .leading, spacing: 24) {
Text("TicTacToe: NEO-GRID")
.font(.largeTitle.weight(.heavy))
Text(game.resultMessage ?? game.turnOwnerLabel)
.font(.title2.weight(.bold))
.foregroundStyle(ApplePieceTheme.color(for: game.currentToken))
HStack(spacing: 24) {
VStack {
Text("X").foregroundStyle(ApplePieceTheme.xColor).font(.headline)
Text(game.scoreX, format: .number).font(.title.weight(.bold))
}
VStack {
Text("DRAWS").foregroundStyle(.secondary).font(.headline)
Text(game.drawCount, format: .number).font(.title.weight(.bold))
}
VStack {
Text("O").foregroundStyle(ApplePieceTheme.oColor).font(.headline)
Text(game.scoreO, format: .number).font(.title.weight(.bold))
}
}
VStack(alignment: .leading, spacing: 14) {
Button("New Game") { game.startNewGame(keepPiece: true) }
Button("Play Online") { gameManager.presentMatchmakerInterface() }
Button("Cycle Grid Size ((game.boardSize.dimension)×(game.boardSize.dimension))") {
let all = BoardSize.allCases
if let i = all.firstIndex(of: game.boardSize) {
game.boardSize = all[(i + 1) % all.count]
game.startNewGame(keepPiece: true)
}
}
}
}
BoardView(
board: game.board,
boardSize: game.boardSize,
currentToken: game.currentToken,
botCandidateIndex: nil,
recommendedIndex: nil,
winningLine: game.winningLine,
isGravityDrop: game.activeGameMode == .gravityDrop,
lastPlacedIndex: game.lastPlacedIndex,
lastDropRows: game.lastDropRows,
moveAnimationID: game.moveAnimationID,
isGameOver: game.isGameOver,
isBotTurn: game.matchMode == .bot && game.currentToken == game.botPiece,
isOnlineOpponentTurn: false,
useLiquidGlass: true,
selectCell: game.humanTapped
)
.frame(width: 640, height: 640)
}
.padding(48)
.onAppear {
game.onlineManager = gameManager
game.botLevel = difficultyManager.selectedLevel
game.startNewGame()
}
}
}
#endif
// ============================================================================
// MARK: - 6. Apple Vision Pro (visionOS)
// ============================================================================
#if os(visionOS)
struct ContentView: View {
@EnvironmentObject private var gameManager: OnlineGameManager
@StateObject private var game = GameViewModel()
@StateObject private var difficultyManager = BotDifficultyManager()
var body: some View {
VStack(spacing: 24) {
HStack(spacing: 24) {
Text("TicTacToe: NEO-GRID")
.font(.title.weight(.heavy))
Spacer()
Text("X: (game.scoreX)  •  Draws: (game.drawCount)  •  O: (game.scoreO)")
.font(.headline)
}
.padding(.horizontal, 28)
Text(game.resultMessage ?? game.turnOwnerLabel)
.font(.title2.weight(.bold))
BoardView(
board: game.board,
boardSize: game.boardSize,
currentToken: game.currentToken,
botCandidateIndex: nil,
recommendedIndex: game.prediction.bestMove?.bestIndex,
winningLine: game.winningLine,
isGravityDrop: game.activeGameMode == .gravityDrop,
lastPlacedIndex: game.lastPlacedIndex,
lastDropRows: game.lastDropRows,
moveAnimationID: game.moveAnimationID,
isGameOver: game.isGameOver,
isBotTurn: game.matchMode == .bot && game.currentToken == game.botPiece,
isOnlineOpponentTurn: false,
useLiquidGlass: true,
selectCell: game.humanTapped
)
.frame(maxWidth: 460, maxHeight: 460)
HStack(spacing: 16) {
Button("New Game") { game.startNewGame(keepPiece: true) }
.buttonStyle(.borderedProminent)
Button("Play Online") { gameManager.presentMatchmakerInterface() }
.buttonStyle(.bordered)
}
}
.padding(28)
.onAppear {
game.onlineManager = gameManager
game.botLevel = difficultyManager.selectedLevel
game.startNewGame()
}
}
}
#endif // os(visionOS)
#Preview {
ContentView()
.environmentObject(OnlineGameManager())
}
