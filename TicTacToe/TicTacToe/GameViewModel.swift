import Foundation
import Combine
import SwiftUI

enum GameResult: Equatable {
    case ongoing
    case win(winner: String, line: [Int])
    case draw
}

@MainActor
final class GameViewModel: ObservableObject {
    @Published var boardSize: BoardSize = .three
    @Published var board: [String] = Array(repeating: "", count: 9)
    @Published var currentToken: String = "X"
    @Published var humanPiece: String = "X"
    @Published var matchMode: MatchMode = .bot
    @Published var activeGameMode: GameMode = .classic
    @Published var botLevel: Int = 3

    @Published var gameResult: GameResult = .ongoing
    @Published var scoreX: Int = 0
    @Published var scoreO: Int = 0
    @Published var drawCount: Int = 0
    @Published var winStreak: Int = 0
    @Published var lastPlacedIndex: Int? = nil
    @Published var lastDropRows: Int = 0
    @Published var moveAnimationID: Int = 0
    @Published var replayBoards: [[String]] = []
    @Published var opponentDisconnected: Bool = false

    weak var onlineManager: OnlineGameManager?

    private var moveHistory: [(board: [String], turn: String, quantumQueue: [Int])] = []
    private var quantumQueue: [Int] = []
    private var botMoveWorkItem: DispatchWorkItem?

    var botPiece: String {
        humanPiece == "X" ? "O" : "X"
    }

    var isGameOver: Bool {
        gameResult != .ongoing
    }

    var winningLine: [Int]? {
        if case .win(_, let line) = gameResult {
            return line
        }
        return nil
    }

    var canUndo: Bool {
        guard !isGameOver, matchMode != .online else { return false }
        if matchMode == .bot {
            return moveHistory.count >= 2 && currentToken == humanPiece
        }
        return !moveHistory.isEmpty
    }

    var resultMessage: String? {
        switch gameResult {
        case .ongoing:
            return nil
        case .draw:
            return "Draw!"
        case .win(let winner, _):
            if matchMode == .bot {
                return winner == humanPiece ? "You win!" : "Bot wins!"
            } else if matchMode == .online {
                return winner == humanPiece ? "You win!" : "Opponent wins!"
            }
            return winner + " wins!"
        }
    }

    var turnOwnerLabel: String {
        if matchMode == .bot {
            return currentToken == humanPiece ? "Your turn" : "Bot thinking…"
        } else if matchMode == .online {
            return currentToken == humanPiece ? "Your turn" : "Opponent’s turn"
        }
        return currentToken + "’s turn"
    }

    func startNewGame(keepPiece: Bool = true) {
        botMoveWorkItem?.cancel()
        botMoveWorkItem = nil

        if !keepPiece {
            humanPiece = "X"
        }

        board = Array(repeating: "", count: boardSize.cellCount)
        currentToken = "X"
        gameResult = .ongoing
        moveHistory = []
        quantumQueue = []
        replayBoards = [board]
        lastPlacedIndex = nil
        lastDropRows = 0

        if matchMode == .bot && humanPiece == "O" {
            triggerBotMove()
        }
    }

    func humanTapped(_ index: Int) {
        guard !isGameOver else { return }
        guard board.indices.contains(index) else { return }

        if matchMode == .bot && currentToken != humanPiece {
            return
        }
        if matchMode == .online && currentToken != humanPiece {
            return
        }

        guard let targetIndex = resolveTargetIndex(for: index) else { return }
        guard board[targetIndex].isEmpty else { return }

        place(token: currentToken, at: targetIndex)

        if matchMode == .online {
            onlineManager?.sendGameMove(cellIndex: targetIndex)
        }

        if !isGameOver && matchMode == .bot && currentToken == botPiece {
            triggerBotMove()
        }
    }

    func receiveOnlineMove(index: Int) {
        guard !isGameOver, board.indices.contains(index), board[index].isEmpty else { return }
        place(token: currentToken, at: index)
    }

    func undoMove() {
        guard canUndo else { return }
        botMoveWorkItem?.cancel()
        botMoveWorkItem = nil

        let steps = matchMode == .bot ? 2 : 1
        guard moveHistory.count >= steps else { return }

        for _ in 0..<steps {
            if let last = moveHistory.popLast() {
                board = last.board
                currentToken = last.turn
                quantumQueue = last.quantumQueue
                if replayBoards.count > 1 {
                    replayBoards.removeLast()
                }
            }
        }
        gameResult = .ongoing
    }

    func resetScores() {
        scoreX = 0
        scoreO = 0
        drawCount = 0
        winStreak = 0
    }

    private func resolveTargetIndex(for index: Int) -> Int? {
        if activeGameMode == .gravityDrop {
            return BoardRules.gravityLandingIndex(for: index, board: board, size: boardSize)
        }
        return board[index].isEmpty ? index : nil
    }

    private func place(token: String, at index: Int) {
        moveHistory.append((board: board, turn: currentToken, quantumQueue: quantumQueue))

        board[index] = token
        let row = index / boardSize.dimension
        lastPlacedIndex = index
        lastDropRows = activeGameMode == .gravityDrop ? max(1, row + 1) : 0
        moveAnimationID += 1

        // Quantum Fading mode: keep at most (winLength * 2 - 1) active pieces on board
        if activeGameMode.rawValue.lowercased().contains("quantum") {
            quantumQueue.append(index)
            let maxActivePieces = max(5, boardSize.winLength * 2 - 1)
            if quantumQueue.count > maxActivePieces {
                let oldest = quantumQueue.removeFirst()
                if oldest != index {
                    board[oldest] = ""
                }
            }
        }

        replayBoards.append(board)

        if let line = BoardRules.winningLine(board: board, size: boardSize) {
            let lineMaker = board[line[0]]
            let actualWinner: String
            if activeGameMode == .inverse {
                actualWinner = lineMaker == "X" ? "O" : "X"
            } else {
                actualWinner = lineMaker
            }
            gameResult = .win(winner: actualWinner, line: line)
            recordWin(for: actualWinner)
            return
        }

        if !board.contains("") {
            gameResult = .draw
            drawCount += 1
            winStreak = 0
            return
        }

        currentToken = currentToken == "X" ? "O" : "X"
    }

    private func recordWin(for winner: String) {
        if winner == "X" {
            scoreX += 1
        } else {
            scoreO += 1
        }

        if matchMode == .bot {
            if winner == humanPiece {
                winStreak += 1
            } else {
                winStreak = 0
            }
        } else {
            winStreak += 1
        }
    }

    private func triggerBotMove() {
        let workItem = DispatchWorkItem { [weak self] in
            self?.botMoveWorkItem = nil
            self?.executeBotMove()
        }
        botMoveWorkItem = workItem
        let delay: Double = boardSize.dimension >= 8 ? 0.25 : 0.45
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func executeBotMove() {
        guard case .ongoing = gameResult else { return }
        guard board.contains("") else { return }

        if let cell = AILogic.chooseMove(
            board: board,
            size: boardSize,
            botPiece: botPiece,
            humanPiece: humanPiece,
            level: botLevel,
            mode: activeGameMode,
            quantumQueue: quantumQueue
        ) {
            guard let targetIndex = resolveTargetIndex(for: cell) else { return }
            place(token: botPiece, at: targetIndex)
        }
    }
}
