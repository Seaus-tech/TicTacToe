import Foundation
import SwiftUI
import Combine
import WidgetKit

// Shared App Group UserDefaults — also used by TicTacToeWidgets.swift.
// Falls back to .standard so the app still works before the App Group
// entitlement is provisioned (e.g., on Simulator without a profile).
private let sharedDefaults: UserDefaults = UserDefaults(suiteName: "group.com.SeausTech.TicTacToe") ?? .standard

@MainActor
final class GameViewModel: ObservableObject {
    @Published var boardSize: BoardSize = .three
    @Published var activeGameMode: GameMode = .classic
    @Published var matchMode: MatchMode = .bot
    @Published var humanPiece: String = "X"
    @Published var currentToken: String = "X"
    @Published var board: [String] = Array(repeating: "", count: 9)
    @Published var moveHistory: [Int] = []
    @Published var replayBoards: [[String]] = [Array(repeating: "", count: 9)]
    @Published var winningLine: [Int]? = nil
    @Published var winner: String? = nil
    @Published var isDraw: Bool = false

    @Published var scoreX: Int = 0
    @Published var scoreO: Int = 0
    @Published var drawCount: Int = 0
    @Published var winStreak: Int = 0

    @Published var lastPlacedIndex: Int? = nil
    @Published var lastDropRows: Int = 0
    @Published var moveAnimationID: Int = 0
    @Published var opponentDisconnected: Bool = false

    @Published var isTutorialMode: Bool = false
    @Published var prediction: BoardPrediction = BoardPrediction(
        isInevitableTie: false,
        tieHintMessage: nil,
        bestMove: nil
    )

    // Wave 2: Chaos Power-Ups, Fog of War, Blitz Clock & Boss Campaign
    @Published var isChaosMode: Bool = false
    @Published var chaosState: ChaosArenaState = ChaosArenaState()
    @Published var isFogOfWar: Bool = false
    @Published var activeBossID: Int? = nil
    @AppStorage("defeatedBossIDs") private var defeatedBossRaw: String = ""

    // Feature 5: local Glicko-lite rating + rematch queue
    let ratingStore = RatingStore()
    let rematchQueue = RematchQueue()

    let blitzClock = BlitzClockManager()

    var botLevel: Int = 2
    weak var onlineManager: OnlineGameManager?

    private var botTask: Task<Void, Never>?

    init() {
        // Restore the persisted win streak so widgets and Siri queries agree
        // with the in-game Score tab across launches.
        winStreak = sharedDefaults.integer(forKey: "winStreak")

        blitzClock.onTimeout = { [weak self] in
            self?.handleTurnTimeout()
        }
    }

    var botPiece: String {
        humanPiece == "X" ? "O" : "X"
    }

    var isGameOver: Bool {
        winner != nil || isDraw
    }

    var canUndo: Bool {
        guard !isGameOver, matchMode != .online, !isChaosMode else { return false }
        if matchMode == .bot {
            return moveHistory.count >= 2 && currentToken == humanPiece
        }
        return !moveHistory.isEmpty
    }

    var turnOwnerLabel: String {
        if matchMode == .bot {
            return currentToken == humanPiece ? "Your turn" : "Bot thinking…"
        } else if matchMode == .online {
            let opponent = onlineManager?.opponentName ?? "Opponent"
            return currentToken == humanPiece ? "Your turn vs. " + opponent : opponent + "’s turn"
        }
        return currentToken + "’s turn"
    }

    var resultMessage: String? {
        if let winner {
            if matchMode == .bot {
                return winner == humanPiece ? "You win!" : "Bot wins!"
            } else if matchMode == .online {
                let opponent = onlineManager?.opponentName ?? "Opponent"
                return winner == humanPiece ? "You beat " + opponent + "!" : opponent + " wins!"
            }
            return winner + " wins!"
        }
        if isDraw {
            return "It’s a draw!"
        }
        return nil
    }

    func startNewGame(keepPiece: Bool = false) {
        botTask?.cancel()
        if !keepPiece && matchMode == .bot {
            humanPiece = "X"
        }
        if matchMode != .bot {
            isTutorialMode = false
        }
        currentToken = "X"
        let total = boardSize.dimension * boardSize.dimension
        board = Array(repeating: "", count: total)
        moveHistory = []
        replayBoards = [board]
        winningLine = nil
        winner = nil
        isDraw = false
        lastPlacedIndex = nil
        lastDropRows = 0
        chaosState = ChaosArenaState()

        blitzClock.startTurn()
        updatePrediction()

        if matchMode == .bot && humanPiece == "O" {
            scheduleBotTurn()
        }
    }

    func armPowerUp(_ powerUp: ChaosPowerUp) {
        guard isChaosMode, !isGameOver else { return }
        if chaosState.armedPowerUp == powerUp {
            chaosState.armedPowerUp = nil
        } else if chaosState.energy(for: currentToken) >= powerUp.cost {
            chaosState.armedPowerUp = powerUp
        }
    }

    func humanTapped(_ index: Int) {
        guard !isGameOver else { return }
        if matchMode == .bot && currentToken != humanPiece { return }
        if matchMode == .online && currentToken != humanPiece { return }

        // Handle armed Chaos Power-Up first
        if isChaosMode, let armed = chaosState.armedPowerUp {
            // Recall is special — it doesn't target a cell; it removes the last
            // piece and returns the turn to the current player for a fresh move.
            if armed == .recall {
                applyRecall()
                return
            }

            var mutableBoard = board
            if chaosState.apply(armed, at: index, board: &mutableBoard, dimension: boardSize.dimension, currentToken: currentToken) {
                board = mutableBoard
                replayBoards.append(board)
                SoundAndHaptics.shared.playPowerUpTriggered()
                evaluateBoardStateAfterMutation(actorToken: currentToken)
                if !isGameOver && matchMode == .bot && currentToken == botPiece {
                    scheduleBotTurn()
                }
            }
            return
        }

        guard let targetIndex = resolvedTargetIndex(for: index) else { return }
        place(token: currentToken, at: targetIndex)

        if matchMode == .online {
            onlineManager?.sendGameMove(cellIndex: targetIndex)
        } else if matchMode == .bot && !isGameOver && currentToken == botPiece {
            scheduleBotTurn()
        }
    }

    func receiveOnlineMove(index: Int) {
        guard matchMode == .online, !isGameOver else { return }
        guard let targetIndex = resolvedTargetIndex(for: index) else { return }
        place(token: currentToken, at: targetIndex)
    }

    func undoMove() {
        guard canUndo else { return }
        botTask?.cancel()

        let steps = matchMode == .bot ? 2 : 1
        for _ in 0..<steps {
            guard let last = moveHistory.popLast() else { break }
            board[last] = ""
            if replayBoards.count > 1 {
                replayBoards.removeLast()
            }
            currentToken = currentToken == "X" ? "O" : "X"
        }
        lastPlacedIndex = moveHistory.last
        lastDropRows = 0
        winningLine = nil
        winner = nil
        isDraw = false
        updatePrediction()
    }

    func resetScores() {
        scoreX = 0
        scoreO = 0
        drawCount = 0
        winStreak = 0
        sharedDefaults.set(0, forKey: "winStreak")
        WidgetCenter.shared.reloadTimelines(ofKind: "WinStreakWidget")
    }

    func updatePrediction() {
        #if canImport(ActivityKit)
        let opponentStr: String = {
            switch matchMode {
            case .bot: return "Bot Lv.\(botLevel)"
            case .online: return onlineManager?.opponentName ?? "Online Rival"
            case .localPassAndPlay: return "Player 2"
            }
        }()
        let isYourTurn = (matchMode == .localPassAndPlay) || (currentToken == humanPiece)
        let deadline: Date? = (blitzClock.isEnabled && !isGameOver)
            ? Date().addingTimeInterval(TimeInterval(blitzClock.remainingSeconds))
            : nil
        LiveActivityManager.shared.syncMatch(
            statusText: resultMessage ?? turnOwnerLabel,
            currentToken: currentToken,
            opponentLabel: opponentStr,
            scoreX: scoreX,
            scoreO: scoreO,
            boardSummary: "\(boardSize.subtitle) · \(activeGameMode.displayName)",
            isYourTurn: isYourTurn,
            isGameOver: isGameOver,
            moveCount: moveHistory.count,
            turnDeadline: deadline
        )
        #endif

        guard !isGameOver else {
            prediction = BoardPrediction(isInevitableTie: false, tieHintMessage: nil, bestMove: nil)
            return
        }
        let showMoveHint = isTutorialMode && matchMode == .bot && currentToken == humanPiece
        prediction = PlacePrediction.analyze(
            board: board,
            boardSize: boardSize,
            gameMode: activeGameMode,
            currentToken: currentToken,
            includeMoveHint: showMoveHint
        )
    }

    private func handleTurnTimeout() {
        guard !isGameOver, blitzClock.isEnabled else { return }
        let forfeitingToken = currentToken
        let winningToken = forfeitingToken == "X" ? "O" : "X"
        winner = winningToken
        recordOutcome(winnerToken: winningToken)
        blitzClock.stop()
        updatePrediction()
    }

    private func resolvedTargetIndex(for index: Int) -> Int? {
        let n = boardSize.dimension
        guard index >= 0 && index < n * n else { return nil }

        if activeGameMode == .gravityDrop {
            let col = index % n
            for row in stride(from: n - 1, through: 0, by: -1) {
                let candidate = row * n + col
                if board[candidate].isEmpty && chaosState.ghostCells[candidate] == nil {
                    return candidate
                }
            }
            return nil
            }
            // Ghost cells count as blocked (empty on the board but reserved)
            if isChaosMode && chaosState.ghostCells[index] != nil { return nil }
            return board[index].isEmpty ? index : nil
            }
            private func place(token: String, at index: Int) {
            let n = boardSize.dimension
            // Expire ghost decoys placed by the opponent on this actor's previous turn
            if isChaosMode {
            chaosState.expireGhosts(for: token)
            }
            board[index] = token
            let row = index / n
            lastPlacedIndex = index
            lastDropRows = activeGameMode == .gravityDrop ? max(1, row + 1) : 0
            moveAnimationID += 1
            SoundAndHaptics.shared.playPiecePlaced(
            isX: token == "X",
            isGravityDrop: activeGameMode == .gravityDrop
            )
            if activeGameMode == .quantumFading {
            let maxActivePieces = max(6, n * 2)
            let tokenMoves = moveHistory.filter { board[$0] == token && !chaosState.shieldedCells.contains($0) }
            if tokenMoves.count >= maxActivePieces, let oldest = tokenMoves.first {
            board[oldest] = ""
            }
            }
            if isChaosMode {
            chaosState.awardTurnEnergy(for: token)
            }
            moveHistory.append(index)
            replayBoards.append(board)
            evaluateBoardStateAfterMutation(actorToken: token)
            }
            private func evaluateBoardStateAfterMutation(actorToken: String) {
            if let line = checkWinningLine(for: actorToken) {
            winningLine = line
            if activeGameMode == .inverse {
            winner = actorToken == "X" ? "O" : "X"
            } else {
            winner = actorToken
            }
            recordOutcome(winnerToken: winner)
            blitzClock.stop()
            updatePrediction()
            return
            }
            if !board.contains("") {
            isDraw = true
            drawCount += 1
            winStreak = 0
            sharedDefaults.set(0, forKey: "winStreak")
            WidgetCenter.shared.reloadTimelines(ofKind: "WinStreakWidget")
            SoundAndHaptics.shared.playDrawTone()
            ratingStore.record(result: .draw, size: boardSize, mode: activeGameMode)
            rematchQueue.offer()
            blitzClock.stop()
            updatePrediction()
            return
            }
            currentToken = actorToken == "X" ? "O" : "X"
            blitzClock.startTurn()
            updatePrediction()
            }
            private func recordOutcome(winnerToken: String?) {
            guard let winnerToken else { return }
            if winnerToken == "X" {
            scoreX += 1
            } else {
            scoreO += 1
            }
            if matchMode == .bot || matchMode == .online {
            let didHumanWin = (winnerToken == humanPiece)
            if didHumanWin {
            winStreak += 1
            sharedDefaults.set(winStreak, forKey: "winStreak")
            WidgetCenter.shared.reloadTimelines(ofKind: "WinStreakWidget")
            SoundAndHaptics.shared.playWinFanfare()
            onlineManager?.submitScore(winStreak)
            if let bossID = activeBossID {
            var defeated = Set(defeatedBossRaw.split(separator: ",").compactMap { Int($0) })
            defeated.insert(bossID)
            defeatedBossRaw = defeated.map(String.init).joined(separator: ",")
            WidgetCenter.shared.reloadTimelines(ofKind: "BossCampaignWidget")
            }
            } else {
            winStreak = 0
            sharedDefaults.set(0, forKey: "winStreak")
            WidgetCenter.shared.reloadTimelines(ofKind: "WinStreakWidget")
            SoundAndHaptics.shared.playDrawTone()
            }
            onlineManager?.reportMatchAchievements(
            didWin: didHumanWin,
            botLevel: botLevel,
            boardDimension: boardSize.dimension,
            winStreak: winStreak,
            isOnline: matchMode == .online
            )
            // Record Glicko-lite result and submit peak rating to Game Center
            let glickoResult: GlickoResult = didHumanWin ? .win : .loss
            ratingStore.record(result: glickoResult, size: boardSize, mode: activeGameMode)
            let peakRating = Int(ratingStore.highestRating.r.rounded())
            onlineManager?.submitRating(peakRating)
            } else {
            SoundAndHaptics.shared.playWinFanfare()
            let humanWonLocal = (winnerToken == "X")
            ratingStore.record(result: humanWonLocal ? .win : .loss, size: boardSize, mode: activeGameMode)
            }
            // Offer rematch after every game ends
            rematchQueue.offer()
            }
            private func scheduleBotTurn() {
            botTask?.cancel()
            let boardSnapshot = board
            let sizeSnapshot = boardSize
            let modeSnapshot = activeGameMode
            let botToken = botPiece
            let humanToken = humanPiece
            let level = botLevel
            let chaosEnabled = isChaosMode
            let chaosSnapshot = chaosState
            botTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled, let self else { return }
            // 1. Check if the bot should trigger a Chaos Power-Up as its turn action
            if chaosEnabled,
            let action = ChaosBotPlanner.preMovePowerUp(
            board: boardSnapshot,
            state: chaosSnapshot,
            size: sizeSnapshot,
            gameMode: modeSnapshot,
            botPiece: botToken,
            humanPiece: humanToken,
            level: level
            ) {
            var mutableBoard = self.board
            if self.chaosState.apply(
            action.powerUp,
            at: action.targetIndex,
            board: &mutableBoard,
            dimension: sizeSnapshot.dimension,
            currentToken: botToken
            ) {
            self.board = mutableBoard
            self.replayBoards.append(self.board)
            SoundAndHaptics.shared.playPowerUpTriggered()
            self.evaluateBoardStateAfterMutation(actorToken: botToken)
            return
            }
            }
            // 2. Standard AI move selection (single action per turn — no bonus post-move shield)
            let move = await Task.detached(priority: .userInitiated) {
            AILogic.chooseMove(
            board: boardSnapshot,
            size: sizeSnapshot,
            botPiece: botToken,
            humanPiece: humanToken,
            level: level,
            mode: modeSnapshot
            )
            }.value
            guard !Task.isCancelled else { return }
            if let move, let resolved = self.resolvedTargetIndex(for: move) {
            self.place(token: botToken, at: resolved)
            }
            }
            }
            private func checkWinningLine(for token: String) -> [Int]? {
            let n = boardSize.dimension
            let target = boardSize.winLength
            let directions = [(0, 1), (1, 0), (1, 1), (1, -1)]
            for r in 0..<n {
            for c in 0..<n {
            guard board[r * n + c] == token else { continue }
            for (dr, dc) in directions {
            var line: [Int] = []
            for step in 0..<target {
            let nr = r + dr * step
            let nc = c + dc * step
            guard nr >= 0, nr < n, nc >= 0, nc < n else { break }
            let idx = nr * n + nc
            guard board[idx] == token else { break }
            line.append(idx)
            }
            if line.count == target {
            return line
            }
            }
            }
            }
            return nil
            }
            // ----------------------------------------------------------------
            // MARK: - Recall power-up
            // ----------------------------------------------------------------
            /// Removes the acting player's most recently placed piece from the board
            /// and keeps the turn with that player so they can place again freely.
            private func applyRecall() {
            guard isChaosMode else { return }
            // Find the last move belonging to the current token
            let lastOwnMove = moveHistory.last(where: { board[$0] == currentToken })
            guard let recallIndex = lastOwnMove else {
            chaosState.armedPowerUp = nil
            return
            }
            // Deduct cost and disarm
            let energy = chaosState.energy(for: currentToken)
            guard energy >= ChaosPowerUp.recall.cost else {
            chaosState.armedPowerUp = nil
            return
            }
            chaosState.spend(.recall, for: currentToken)
            // Remove the piece
            board[recallIndex] = ""
            if let pos = moveHistory.lastIndex(of: recallIndex) {
            moveHistory.remove(at: pos)
            }
            if replayBoards.count > 1 { replayBoards.removeLast() }
            replayBoards.append(board)
            SoundAndHaptics.shared.playPowerUpTriggered()
            // Turn stays with currentToken — no token flip, no bot schedule
            updatePrediction()
            }
            }
