#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

#if !os(watchOS) && !os(tvOS) && !os(visionOS)

import GameKit

private enum AppSection: Hashable {
    case play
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
    @State private var showPiecePicker = false
    @AppStorage("appAppearance") private var appearance = 0
    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true

    var body: some View {
        NavigationSplitView {
            GameSidebar(
                selection: $selectedSection,
                scoreX: game.scoreX,
                scoreO: game.scoreO,
                drawCount: game.drawCount
            )
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
        } detail: {
            detailContent
                .navigationTitle(title(for: selectedSection ?? .play))
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if selectedSection == .play {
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
                            Button("How to Play") {
                                showHowToPlay = true
                            }
                            Button("What’s New") {
                                showWhatsNew = true
                            }
                        } label: {
                            Label("More", systemImage: "ellipsis.circle")
                        }
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(.accentColor)
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewView(isPresented: $showWhatsNew)
                .preferredColorScheme(preferredColorScheme)
        }
        .sheet(isPresented: $showHowToPlay, onDismiss: completeHowToPlay) {
            HowToPlayView(isPresented: $showHowToPlay)
                .preferredColorScheme(preferredColorScheme)
        }
        .sheet(isPresented: $showPiecePicker) {
            PiecePickerSheet(humanPiece: $game.humanPiece) {
                showPiecePicker = false
                startFreshGame()
            }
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
        }
        .onChange(of: selectedBoardSize) { _, newSize in
            game.boardSize = newSize
            startFreshGame()
        }
        .onChange(of: activeMode) { _, newMode in
            guard gameManager.currentMatch == nil else { return }
            game.matchMode = newMode

            if newMode == .bot {
                showPiecePicker = true
            } else {
                game.humanPiece = "X"
                startFreshGame()
            }
        }
        .onChange(of: gameManager.currentMatch == nil) { _, isNil in
            if !isNil {
                activeMode = .online
                game.matchMode = .online
                setupOnlineMoveListener()
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selectedSection ?? .play {
        case .play:
            GameView(
                game: game,
                activeMode: activeMode,
                useLiquidGlass: useLiquidGlass,
                onNewGame: newGameRequested,
                onOnlinePlay: gameManager.presentMatchmakerInterface
            )
        case .options:
            GameOptionsView(
                activeMode: $activeMode,
                selectedGameMode: $selectedGameMode,
                selectedBoardSize: $selectedBoardSize,
                difficulty: Binding(
                    get: { difficultyManager.selectedLevel },
                    set: setDifficulty
                ),
                useLiquidGlass: $useLiquidGlass,
                onlineAvailable: gameManager.isPlayerAuthenticated,
                onOnlinePlay: gameManager.presentMatchmakerInterface
            )
        case .score:
            ScoreView(
                scoreX: game.scoreX,
                scoreO: game.scoreO,
                draws: game.drawCount,
                winStreak: game.winStreak,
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
        case .play: "Tic Tac Toe"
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

    private func newGameRequested() {
        if activeMode == .bot {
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

    private func completeHowToPlay() {
        hasSeenHowToPlay = true
        guard let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
              lastTrackedVersion != version else { return }

        lastTrackedVersion = version
        Task { @MainActor in
            await Task.yield()
            showWhatsNew = true
        }
    }

    private func setupOnlineMoveListener() {
        gameManager.onMoveReceived = { index in
            game.receiveOnlineMove(index: index)
        }
        gameManager.onOpponentDisconnected = {
            game.opponentDisconnected = true
        }
        gameManager.onMatchStarted = { isFirst in
            game.humanPiece = isFirst ? "X" : "O"
            game.currentToken = "X"
            game.matchMode = .online
            game.startNewGame(keepPiece: true)
        }
        gameManager.onResetReceived = {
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
        activeMode = .bot
        game.matchMode = .bot
        game.startNewGame()
    }
}

private struct GameSidebar: View {
    @Binding var selection: AppSection?
    let scoreX: Int
    let scoreO: Int
    let drawCount: Int

    var body: some View {
        List(selection: $selection) {
            Section {
                Label("Play", systemImage: "gamecontroller")
                    .tag(AppSection.play)
                Label("Game Options", systemImage: "slider.horizontal.3")
                    .tag(AppSection.options)
                Label("Score", systemImage: "chart.bar")
                    .tag(AppSection.score)
            }

            Section("This Session") {
                LabeledContent("X") {
                    Text(scoreX, format: .number)
                        .fontWeight(.semibold)
                        .foregroundStyle(ApplePieceTheme.xColor)
                }
                LabeledContent("O") {
                    Text(scoreO, format: .number)
                        .fontWeight(.semibold)
                        .foregroundStyle(ApplePieceTheme.oColor)
                }
                LabeledContent("Draws") {
                Text(drawCount, format: .number)
                }
                }
                }
                .navigationTitle("Tic Tac Toe")
                .listStyle(.sidebar)
                }
                }
                private struct GameView: View {
                @ObservedObject var game: GameViewModel
                let activeMode: MatchMode
                let useLiquidGlass: Bool
                let onNewGame: () -> Void
                let onOnlinePlay: () -> Void
                @State private var replayStep: Int?
                @State private var botCandidateIndex: Int?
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
                let maxBoardSide: CGFloat = game.boardSize.dimension >= 8 ? 540 : 420
                VStack(spacing: 20) {
                ScoreSummary(
                scoreX: game.scoreX,
                scoreO: game.scoreO,
                draws: game.drawCount,
                useLiquidGlass: useLiquidGlass
                )
                GameStatus(
                text: replayStep == nil ? (game.resultMessage ?? game.turnOwnerLabel) : "Reviewing game",
                subtitle: game.boardSize.subtitle,
                isComplete: game.isGameOver,
                isThinking: isBotThinking,
                token: game.currentToken
                )
                BoardView(
                board: displayedBoard,
                boardSize: game.boardSize,
                currentToken: game.currentToken,
                botCandidateIndex: isBotThinking ? botCandidateIndex : nil,
                winningLine: isReviewing ? nil : game.winningLine,
                isGravityDrop: game.activeGameMode == .gravityDrop,
                lastPlacedIndex: isReviewing ? nil : game.lastPlacedIndex,
                lastDropRows: game.lastDropRows,
                moveAnimationID: game.moveAnimationID,
                isGameOver: game.isGameOver || isReviewing,
                isBotTurn: isReviewing || (activeMode == .bot && game.currentToken == game.botPiece),
                isOnlineOpponentTurn: isReviewing || (activeMode == .online && game.currentToken != game.humanPiece),
                useLiquidGlass: useLiquidGlass,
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
                .onChange(of: game.replayBoards.count) { _, count in
                if count == 0 {
                replayStep = nil
                }
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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
                .buttonStyle(.borderedProminent)
                }
                }
                private var actionControls: some View {
                VStack(spacing: 10) {
                HStack(spacing: 12) {
                Button {
                game.undoMove()
                } label: {
                Label(activeMode == .bot ? "Undo Turn" : "Undo Move", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
                .disabled(!game.canUndo)
                Button("New Game", action: onNewGame)
                .buttonStyle(.borderedProminent)
                }
                HStack(spacing: 12) {
                Button("Play Online", action: onOnlinePlay)
                .buttonStyle(.bordered)
                if game.isGameOver && !game.replayBoards.isEmpty {
                Button {
                replayStep = 0
                } label: {
                Label("Review Game", systemImage: "backward.end")
                }
                .buttonStyle(.bordered)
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
                let useLiquidGlass: Bool
                var body: some View {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                HStack(spacing: 0) {
                ScoreValue(title: "X", value: scoreX, color: ApplePieceTheme.xColor)
                Divider().frame(height: 36)
                ScoreValue(title: "Draws", value: draws, color: .secondary)
                Divider().frame(height: 36)
                ScoreValue(title: "O", value: scoreO, color: ApplePieceTheme.oColor)
                }
                .frame(maxWidth: 360)
                .padding(.vertical, 10)
                .appleBoardGlass(enabled: useLiquidGlass, in: shape)
                }
                }
                private struct ScoreValue: View {
                let title: String
                let value: Int
                let color: Color
                var body: some View {
                VStack(spacing: 2) {
                Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(color)
                Text(value, format: .number)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity)
                }
                }
                private struct GameStatus: View {
                let text: String
                let subtitle: String
                let isComplete: Bool
                let isThinking: Bool
                let token: String
                var body: some View {
                VStack(spacing: 4) {
                Label {
                Text(text)
                .font(.headline)
                } icon: {
                Image(systemName: isComplete ? "flag.checkered" : (isThinking ? "sparkles" : "circle.fill"))
                .foregroundStyle(isComplete ? AnyShapeStyle(.secondary) : AnyShapeStyle(ApplePieceTheme.color(for: token)))
                .symbolEffect(.pulse, isActive: isThinking)
                }
                .foregroundStyle(isComplete ? .primary : .secondary)
                Text(subtitle)
                .font(.caption)
                .foregroundStyle(.tertiary)
                }
                .animation(.default, value: text)
                }
                }
                private struct BoardView: View {
                let board: [String]
                let boardSize: BoardSize
                let currentToken: String
                let botCandidateIndex: Int?
                let winningLine: [Int]?
                let isGravityDrop: Bool
                let lastPlacedIndex: Int?
                let lastDropRows: Int
                let moveAnimationID: Int
                let isGameOver: Bool
                let isBotTurn: Bool
                let isOnlineOpponentTurn: Bool
                let useLiquidGlass: Bool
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
                LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: n),
                spacing: gridSpacing
                ) {
                ForEach(0..<count) { index in
                let piece = board.indices.contains(index) ? board[index] : ""
                let cellDisabled = !piece.isEmpty || isGameOver || isBotTurn || isOnlineOpponentTurn
                BoardCell(
                index: index,
                dimension: n,
                cellSide: cellSide,
                gridSpacing: gridSpacing,
                piece: piece,
                currentToken: currentToken,
                previewToken: cellDisabled ? nil : currentToken,
                isBotConsidering: botCandidateIndex == index,
                isWinningCell: winningLine?.contains(index) == true,
                isGravityDrop: isGravityDrop,
                isLastPlaced: lastPlacedIndex == index,
                lastDropRows: lastDropRows,
                moveAnimationID: moveAnimationID,
                isDisabled: cellDisabled,
                useLiquidGlass: useLiquidGlass,
                action: { selectCell(index) }
                )
                .aspectRatio(1, contentMode: .fit)
                }
                }
                .id(boardSize)
                .padding(trayPadding)
                .appleBoardGlass(enabled: useLiquidGlass, in: trayShape)
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .aspectRatio(1, contentMode: .fit)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Tic Tac Toe board")
                }
                }
                private struct BoardCell: View {
                let index: Int
                let dimension: Int
                let cellSide: CGFloat
                let gridSpacing: CGFloat
                let piece: String
                let currentToken: String
                let previewToken: String?
                let isBotConsidering: Bool
                let isWinningCell: Bool
                let isGravityDrop: Bool
                let isLastPlaced: Bool
                let lastDropRows: Int
                let moveAnimationID: Int
                let isDisabled: Bool
                let useLiquidGlass: Bool
                let action: () -> Void
                @State private var isHovering = false
                private var cellRadius: CGFloat {
                max(5, min(18, cellSide * 0.22))
                }
                private var glyphFontSize: CGFloat {
                max(11, min(46, cellSide * 0.56))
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
                let isHighlighted = (isHovering && previewToken != nil) || isBotConsidering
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
                .strokeBorder(borderColor, lineWidth: isWinningCell ? 2 : (useLiquidGlass && dimension <= 8 ? 0 : 1))
                )
                .gravityGlassStretch(
                isActive: shouldAnimateGravity,
                rowsFallen: lastDropRows,
                triggerID: moveAnimationID
                )
                pieceGlyph
                .gravityDropPiece(
                isActive: shouldAnimateGravity,
                rowsFallen: lastDropRows,
                cellStep: cellSide + gridSpacing,
                triggerID: moveAnimationID
                )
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
                Image(systemName: piece == "X" ? "xmark" : "circle")
                .font(.system(size: glyphFontSize, weight: .heavy, design: .rounded))
                .foregroundStyle(ApplePieceTheme.gradient(for: piece))
                .transition(.scale(scale: 0.72).combined(with: .opacity))
                } else if isHovering, let previewToken {
                Image(systemName: previewToken == "X" ? "xmark" : "circle")
                .font(.system(size: glyphFontSize * 0.9, weight: .bold, design: .rounded))
                .foregroundStyle(ApplePieceTheme.color(for: previewToken).opacity(0.26))
                } else if isBotConsidering {
                Image(systemName: currentToken == "X" ? "xmark" : "circle")
                .font(.system(size: glyphFontSize * 0.9, weight: .bold, design: .rounded))
                .foregroundStyle(ApplePieceTheme.color(for: currentToken).opacity(0.32))
                }
                }
                private var activeTintColor: Color? {
                if isWinningCell, !piece.isEmpty {
                return ApplePieceTheme.color(for: piece)
                }
                if isHovering, let previewToken {
                return ApplePieceTheme.color(for: previewToken)
                }
                if isBotConsidering {
                return ApplePieceTheme.color(for: currentToken)
                }
                return nil
                }
                private var borderColor: Color {
                if isWinningCell, !piece.isEmpty {
                return ApplePieceTheme.color(for: piece).opacity(0.80)
                }
                if isHovering, let previewToken {
                return ApplePieceTheme.color(for: previewToken).opacity(0.35)
                }
                if isBotConsidering {
                return ApplePieceTheme.color(for: currentToken).opacity(0.40)
                }
                return .primary.opacity(0.12)
                }
                private var cellDescription: String {
                let row = index / dimension + 1
                let column = index % dimension + 1
                let status = piece.isEmpty ? "empty" : piece
                return "Row " + String(row) + ", column " + String(column) + ", " + status
                }
                }
                private struct GameOptionsView: View {
                @Binding var activeMode: MatchMode
                @Binding var selectedGameMode: GameMode
                @Binding var selectedBoardSize: BoardSize
                @Binding var difficulty: Int
                @Binding var useLiquidGlass: Bool
                let onlineAvailable: Bool
                let onOnlinePlay: () -> Void
                var body: some View {
                Form {
                Section("Players") {
                Picker("Game", selection: $activeMode) {
                Text("Play Bot").tag(MatchMode.bot)
                Text("Two Players").tag(MatchMode.localPassAndPlay)
                }
                .pickerStyle(.segmented)
                Button("Play Online", action: onOnlinePlay)
                .disabled(!onlineAvailable)
                }
                Section("Rules") {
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
                Text(selectedGameMode.description)
                .font(.caption)
                .foregroundStyle(.secondary)
                }
                if activeMode == .bot {
                Section("Bot") {
                Picker("Difficulty", selection: $difficulty) {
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
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .padding()
                }
                }
                private struct ScoreView: View {
                let scoreX: Int
                let scoreO: Int
                let draws: Int
                let winStreak: Int
                let isGameCenterAvailable: Bool
                let onShowLeaderboard: () -> Void
                let onReset: () -> Void
                var body: some View {
                Form {
                Section("Current Score") {
                LabeledContent("X") {
                Text(scoreX, format: .number)
                .fontWeight(.semibold)
                .foregroundStyle(ApplePieceTheme.xColor)
                }
                LabeledContent("O") {
                Text(scoreO, format: .number)
                .fontWeight(.semibold)
                .foregroundStyle(ApplePieceTheme.oColor)
                }
                LabeledContent("Draws") {
                Text(draws, format: .number)
                }
                }
                Section("Progress") {
                LabeledContent("Win Streak") {
                Text(winStreak, format: .number)
                }
                }
                Section("Game Center") {
                Button(action: onShowLeaderboard) {
                Label("View Leaderboard", systemImage: "trophy")
                }
                .disabled(!isGameCenterAvailable)
                if !isGameCenterAvailable {
                Text("Sign in to Game Center to view rankings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                }
                }
                Section {
                Button("Reset Score", role: .destructive, action: onReset)
                }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .padding()
                }
                }
                #Preview {
                ContentView()
                .environmentObject(OnlineGameManager())
                }
#endif // !os(watchOS) && !os(tvOS) && !os(visionOS)
