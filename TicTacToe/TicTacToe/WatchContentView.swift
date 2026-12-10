#if os(watchOS)
import SwiftUI
import WatchKit

struct WatchContentView: View {
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var botCandidateIndex: Int?
    @State private var replayStep: Int?
    @State private var showPiecePicker = false
    @AppStorage("useLiquidGlass") private var useLiquidGlass = true

    private var boardSide: CGFloat {
        WKInterfaceDevice.current().screenBounds.width - 42
    }

    private var displayedBoard: [String] {
        guard let replayStep,
              game.replayBoards.indices.contains(replayStep) else {
            return game.board
        }
        return game.replayBoards[replayStep]
    }

    var body: some View {
        TabView {
            watchBoardTab
                .tag(0)

            watchOptionsTab
                .tag(1)
        }
        .tabViewStyle(.verticalPage)
        .sheet(isPresented: $showPiecePicker) {
            watchPiecePickerSheet
        }
        .onAppear(perform: setupGame)
        .onChange(of: selectedGameMode) { _, newMode in
            game.activeGameMode = newMode
            startFreshGame()
        }
        .onChange(of: activeMode) { _, newMode in
            game.matchMode = newMode
            if newMode == .bot {
                showPiecePicker = true
            } else {
                game.humanPiece = "X"
                startFreshGame()
            }
        }
        .onChange(of: game.replayBoards.count) { _, count in
            if count == 0 {
                replayStep = nil
            }
        }
    }

    private var isBotThinking: Bool {
        replayStep == nil && !game.isGameOver && activeMode == .bot && game.currentToken == game.botPiece
    }

    private var watchPiecePickerSheet: some View {
        VStack(spacing: 10) {
            Text("Choose Side")
                .font(.headline)

            HStack(spacing: 10) {
                watchPieceChoice(token: "X", subtitle: "First")
                watchPieceChoice(token: "O", subtitle: "Second")
            }
        }
        .padding(.horizontal, 6)
    }

    private func watchPieceChoice(token: String, subtitle: String) -> some View {
        let color = ApplePieceTheme.color(for: token)
        let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        return Button {
            game.humanPiece = token
            showPiecePicker = false
            startFreshGame()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: token == "X" ? "xmark" : "circle")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(ApplePieceTheme.gradient(for: token))

                Text(subtitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(color)
            }
            .frame(maxWidth: .infinity, minHeight: 68)
            .appleBoardGlass(
                enabled: useLiquidGlass,
                in: cardShape,
                tint: color,
                interactive: false
            )
        }
        .buttonStyle(.plain)
    }

    private func newGameRequested() {
        if activeMode == .bot {
            showPiecePicker = true
        } else {
            startFreshGame()
        }
    }

    private var watchBoardTab: some View {
        let isReviewing = replayStep != nil
        let moveCount = max(game.replayBoards.count - 1, 0)

        return VStack(spacing: 6) {
            // Top Status (Aligned left so it stays clear of the top-right Watch clock)
            HStack(spacing: 4) {
                Image(systemName: isReviewing ? "clock.arrow.circlepath" : (game.isGameOver ? "flag.checkered" : (isBotThinking ? "sparkles" : "circle.fill")))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle((game.isGameOver || isReviewing) ? AnyShapeStyle(.secondary) : AnyShapeStyle(ApplePieceTheme.color(for: game.currentToken)))
                    .symbolEffect(.pulse, isActive: isBotThinking)

                Text(isReviewing ? "Reviewing" : (game.resultMessage ?? game.turnOwnerLabel))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .lineLimit(1)

                Spacer()
            }
            .padding(.horizontal, 6)

            // Crisp Square 3x3 Liquid Glass Watch Grid
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3),
                spacing: 5
            ) {
                ForEach(0..<9) { index in
                    watchCell(for: index, isReviewing: isReviewing)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .padding(6)
            .frame(width: boardSide, height: boardSide)
            .appleBoardGlass(
                enabled: useLiquidGlass,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous),
                interactive: false
            )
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

            // Bottom Controls: Review Stepper OR Score + Action Buttons
            if let step = replayStep {
                HStack(spacing: 8) {
                    Button {
                        replayStep = max(0, step - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.mini)
                    .disabled(step == 0)

                    Text(String(step) + "/" + String(moveCount))
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()

                    Button {
                        replayStep = min(moveCount, step + 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.mini)
                    .disabled(step == moveCount)

                    Button {
                        replayStep = nil
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 10)
            } else {
                HStack(spacing: 8) {
                    Text(game.scoreX, format: .number)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ApplePieceTheme.xColor)
                        .monospacedDigit()

                    Button {
                        game.undoMove()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.mini)
                    .disabled(!game.canUndo)

                    if game.isGameOver && !game.replayBoards.isEmpty {
                        Button {
                            replayStep = 0
                        } label: {
                            Image(systemName: "backward.end")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .controlSize(.mini)
                    }

                    Button(action: newGameRequested) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.mini)

                    Text(game.scoreO, format: .number)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ApplePieceTheme.oColor)
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
            }
        }
        .padding(.horizontal, 4)
    }

    private func watchCell(for index: Int, isReviewing: Bool) -> some View {
        let piece = displayedBoard[index]
        let isWinning = !isReviewing && game.winningLine?.contains(index) == true
        let isConsidering = isBotThinking && botCandidateIndex == index
        let disabled = !piece.isEmpty || game.isGameOver || isBotThinking || isReviewing
        let cellShape = RoundedRectangle(cornerRadius: 9, style: .continuous)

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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appleBoardGlass(
            enabled: useLiquidGlass,
            in: cellShape,
            tint: tint,
            interactive: false
            )
            if !piece.isEmpty {
            Image(systemName: piece == "X" ? "xmark" : "circle")
            .font(.system(size: 20, weight: .heavy, design: .rounded))
            .foregroundStyle(ApplePieceTheme.gradient(for: piece))
            } else if isConsidering {
            Image(systemName: game.currentToken == "X" ? "xmark" : "circle")
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .foregroundStyle(ApplePieceTheme.color(for: game.currentToken).opacity(0.35))
            }
            }
            .rotationEffect(.degrees(isWinning ? -4 : (isConsidering ? -2.5 : 0)))
            }
            .buttonStyle(.plain)
            .disabled(disabled)
            }
            private var watchOptionsTab: some View {
            Form {
            Section("Mode") {
            Picker("Players", selection: $activeMode) {
            Text("Bot").tag(MatchMode.bot)
            Text("Pass & Play").tag(MatchMode.localPassAndPlay)
            }
            Picker("Rules", selection: $selectedGameMode) {
            ForEach(GameMode.allCases) { mode in
            Text(mode.rawValue).tag(mode)
            }
            }
            }
            if activeMode == .bot {
            Section("Bot") {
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
            Section("Score") {
            LabeledContent("X", value: String(game.scoreX))
            LabeledContent("O", value: String(game.scoreO))
            LabeledContent("Draws", value: String(game.drawCount))
            Button("Reset Score", role: .destructive, action: game.resetScores)
            }
            }
            }
            private func setupGame() {
            game.matchMode = activeMode
            game.activeGameMode = selectedGameMode
            game.botLevel = difficultyManager.selectedLevel
            difficultyManager.fetchDifficulty()
            startFreshGame()
            }
            private func startFreshGame() {
            replayStep = nil
            game.matchMode = activeMode
            game.botLevel = difficultyManager.selectedLevel
            game.startNewGame(keepPiece: true)
            }
            }
#endif // os(watchOS)
