import Foundation
import SwiftUI

struct MoveRecommendation: Equatable {
    let bestIndex: Int
    let reason: String
    let isWinningMove: Bool
    let isBlockingMove: Bool
}

struct BoardPrediction: Equatable {
    let isInevitableTie: Bool
    let tieHintMessage: String?
    let bestMove: MoveRecommendation?
}

enum PlacePrediction {
    static func analyze(
        board: [String],
        boardSize: BoardSize,
        gameMode: GameMode,
        currentToken: String,
        includeMoveHint: Bool
    ) -> BoardPrediction {
        let n = boardSize.dimension
        let emptyCount = board.filter { $0.isEmpty }.count
        guard emptyCount > 0 else {
            return BoardPrediction(isInevitableTie: false, tieHintMessage: nil, bestMove: nil)
        }

        var isTieLocked = false
        var bestMove: MoveRecommendation? = nil

        if gameMode == .classic && n == 3 && emptyCount <= 9 {
            let outcome = evaluateExactMinimax(board: board, currentToken: currentToken)
            if outcome.score == 0 && emptyCount <= 6 {
                isTieLocked = true
            }
            if includeMoveHint, let idx = outcome.bestIndex {
                bestMove = describeMove(
                    index: idx,
                    board: board,
                    boardSize: boardSize,
                    gameMode: gameMode,
                    token: currentToken,
                    minimaxScore: outcome.score
                )
            }
        } else {
            if gameMode == .classic && emptyCount <= max(4, n) && !hasAnyOpenWinningLine(board: board, boardSize: boardSize) {
                isTieLocked = true
            }
            if includeMoveHint, let idx = heuristicBestMove(board: board, boardSize: boardSize, gameMode: gameMode, token: currentToken) {
                bestMove = describeMove(
                    index: idx,
                    board: board,
                    boardSize: boardSize,
                    gameMode: gameMode,
                    token: currentToken,
                    minimaxScore: nil
                )
            }
        }

        let hint = isTieLocked
            ? "Inevitable tie — neither player can force a win unless someone makes a major mistake."
            : nil

        return BoardPrediction(
            isInevitableTie: isTieLocked,
            tieHintMessage: hint,
            bestMove: bestMove
        )
    }

    private struct MinimaxResult {
        let score: Int
        let bestIndex: Int?
    }

    private static func evaluateExactMinimax(board: [String], currentToken: String) -> MinimaxResult {
        var mutableBoard = board
        let maximizing = (currentToken == "X")
        var bestScore = maximizing ? -100 : 100
        var bestMove: Int? = nil

        // Prefer Center (4), then Corners (0, 2, 6, 8), then Edges (1, 3, 5, 7) when minimax scores tie
        let searchOrder = [4, 0, 2, 6, 8, 1, 3, 5, 7]
        for idx in searchOrder where mutableBoard[idx].isEmpty {
            mutableBoard[idx] = currentToken
            let score = minimax(
                board: &mutableBoard,
                depth: 0,
                alpha: -100,
                beta: 100,
                isMaximizingX: !maximizing
            )
            mutableBoard[idx] = ""

            if maximizing {
                if score > bestScore {
                    bestScore = score
                    bestMove = idx
                }
            } else {
                if score < bestScore {
                    bestScore = score
                    bestMove = idx
                }
            }
        }

        return MinimaxResult(score: bestScore, bestIndex: bestMove)
    }

    private static func minimax(
        board: inout [String],
        depth: Int,
        alpha: Int,
        beta: Int,
        isMaximizingX: Bool
    ) -> Int {
        if let winner = checkThreeByThreeWinner(board) {
            return winner == "X" ? (10 - depth) : (depth - 10)
        }
        if !board.contains("") {
            return 0
        }

        var alpha = alpha
        var beta = beta

        if isMaximizingX {
            var maxEval = -100
            for idx in 0..<9 where board[idx].isEmpty {
                board[idx] = "X"
                let eval = minimax(board: &board, depth: depth + 1, alpha: alpha, beta: beta, isMaximizingX: false)
                board[idx] = ""
                maxEval = max(maxEval, eval)
                alpha = max(alpha, eval)
                if beta <= alpha { break }
            }
            return maxEval
        } else {
            var minEval = 100
            for idx in 0..<9 where board[idx].isEmpty {
                board[idx] = "O"
                let eval = minimax(board: &board, depth: depth + 1, alpha: alpha, beta: beta, isMaximizingX: true)
                board[idx] = ""
                minEval = min(minEval, eval)
                beta = min(beta, eval)
                if beta <= alpha { break }
            }
            return minEval
        }
    }

    private static func checkThreeByThreeWinner(_ b: [String]) -> String? {
        let lines: [[Int]] = [
            [ 0, 1, 2 ], [ 3, 4, 5 ], [ 6, 7, 8 ],
            [ 0, 3, 6 ], [ 1, 4, 7 ], [ 2, 5, 8 ],
            [ 0, 4, 8 ], [ 2, 4, 6 ]
        ]
        for line in lines {
            let a = b[line[0]]
            if !a.isEmpty && a == b[line[1]] && a == b[line[2]] {
                return a
            }
        }
        return nil
    }

    private static func hasAnyOpenWinningLine(board: [String], boardSize: BoardSize) -> Bool {
        let n = boardSize.dimension
        let target = boardSize.winLength
        let dirs = [(0, 1), (1, 0), (1, 1), (1, -1)]

        for r in 0..<n {
            for c in 0..<n {
                for (dr, dc) in dirs {
                    var seenX = false
                    var seenO = false
                    var valid = true
                    for step in 0..<target {
                        let nr = r + dr * step
                        let nc = c + dc * step
                        guard nr >= 0, nr < n, nc >= 0, nc < n else {
                            valid = false
                            break
                        }
                        let cell = board[nr * n + nc]
                        if cell == "X" { seenX = true }
                        if cell == "O" { seenO = true }
                    }
                    if valid && !(seenX && seenO) {
                        return true
                    }
                }
            }
        }
        return false
    }

    private static func heuristicBestMove(
        board: [String],
        boardSize: BoardSize,
        gameMode: GameMode,
        token: String
    ) -> Int? {
        let opponent = token == "X" ? "O" : "X"
        let candidates = legalMoves(board: board, boardSize: boardSize, gameMode: gameMode)
        guard !candidates.isEmpty else { return nil }

        for idx in candidates {
            var copy = board
            copy[idx] = token
            if isWinningBoard(copy, boardSize: boardSize, token: token) {
                return idx
            }
        }

        for idx in candidates {
            var copy = board
            copy[idx] = opponent
            if isWinningBoard(copy, boardSize: boardSize, token: opponent) {
                return idx
            }
        }

        let n = boardSize.dimension
        let center = (n / 2) * n + (n / 2)
        if candidates.contains(center) {
            return center
        }

        let corners = [0, n - 1, (n - 1) * n, n * n - 1]
        if let corner = corners.first(where: { candidates.contains($0) }) {
            return corner
        }

        return candidates.first
    }

    private static func legalMoves(board: [String], boardSize: BoardSize, gameMode: GameMode) -> [Int] {
        let n = boardSize.dimension
        if gameMode == .gravityDrop {
            var drops: [Int] = []
            for col in 0..<n {
                for row in stride(from: n - 1, through: 0, by: -1) {
                    let idx = row * n + col
                    if board[idx].isEmpty {
                        drops.append(idx)
                        break
                    }
                }
            }
            return drops
        }
        return board.indices.filter { board[$0].isEmpty }
    }

    private static func isWinningBoard(_ board: [String], boardSize: BoardSize, token: String) -> Bool {
        let n = boardSize.dimension
        let target = boardSize.winLength
        let dirs = [(0, 1), (1, 0), (1, 1), (1, -1)]
        for r in 0..<n {
            for c in 0..<n where board[r * n + c] == token {
                for (dr, dc) in dirs {
                    var count = 0
                    for step in 0..<target {
                        let nr = r + dr * step
                        let nc = c + dc * step
                        guard nr >= 0, nr < n, nc >= 0, nc < n, board[nr * n + nc] == token else { break }
                        count += 1
                    }
                    if count == target { return true }
                }
            }
        }
        return false
    }

    private static func describeMove(
        index: Int,
        board: [String],
        boardSize: BoardSize,
        gameMode: GameMode,
        token: String,
        minimaxScore: Int?
    ) -> MoveRecommendation {
        let n = boardSize.dimension
        let opponent = token == "X" ? "O" : "X"
        let row = index / n + 1
        let col = index % n + 1
        let coord = "Row " + String(row) + ", Col " + String(col)

        var winTest = board
        winTest[index] = token
        let isWin = isWinningBoard(winTest, boardSize: boardSize, token: token)

        var blockTest = board
        blockTest[index] = opponent
        let isBlock = isWinningBoard(blockTest, boardSize: boardSize, token: opponent)

        if isWin {
            return MoveRecommendation(
                bestIndex: index,
                reason: "Play " + coord + " to complete " + String(boardSize.winLength) + " in a row and win!",
                isWinningMove: true,
                isBlockingMove: false
                )
                }
                if isBlock {
                return MoveRecommendation(
                bestIndex: index,
                reason: "Play " + coord + " to block " + opponent + "’s winning threat.",
                isWinningMove: false,
                isBlockingMove: true
                )
                }
                if index == (n / 2) * n + (n / 2) {
                return MoveRecommendation(
                bestIndex: index,
                reason: "Claim the center (" + coord + ") to control the most winning lines.",
                isWinningMove: false,
                isBlockingMove: false
                )
                }
                if [0, n - 1, (n - 1) * n, n * n - 1].contains(index) {
                return MoveRecommendation(
                bestIndex: index,
                reason: "Take a corner (" + coord + ") to set up two-way fork threats.",
                isWinningMove: false,
                isBlockingMove: false
                )
                }
                if minimaxScore == 0 {
                return MoveRecommendation(
                bestIndex: index,
                reason: "Play " + coord + " to hold the draw and prevent an opponent fork.",
                isWinningMove: false,
                isBlockingMove: false
                )
                }
                return MoveRecommendation(
                bestIndex: index,
                reason: "Best move: " + coord + " keeps pressure on the board.",
                isWinningMove: false,
                isBlockingMove: false
                )
                }
                }
                struct TiePredictionBanner: View {
                let message: String
                var body: some View {
                HStack(spacing: 8) {
                Image(systemName: "equal.circle.fill")
                .foregroundStyle(.orange)
                Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.orange.opacity(0.35), lineWidth: 1)
                )
                }
                }
