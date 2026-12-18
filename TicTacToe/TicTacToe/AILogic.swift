import Foundation

enum AILogic {
    static func chooseMove(
        board: [String],
        size: BoardSize,
        botPiece: String,
        humanPiece: String,
        level: Int,
        mode: GameMode
    ) -> Int? {
        let candidates = legalMoves(board: board, size: size, mode: mode)
        guard !candidates.isEmpty else { return nil }
        if candidates.count == 1 { return candidates[0] }

        // Level 1 (Easy): Mostly random moves, occasionally blocks an obvious 1-move loss
        if level <= 1 {
            if Int.random(in: 1...100) <= 25,
               let block = immediateBlockMove(board: board, candidates: candidates, size: size, mode: mode, botPiece: botPiece, humanPiece: humanPiece) {
                return block
            }
            return candidates.randomElement()
        }

        // Rank all legal moves from best to worst using depth-bounded Alpha-Beta + tactical heuristics
        let maxDepth: Int
        switch level {
        case 2: maxDepth = 2   // Normal
        case 3: maxDepth = 4   // Medium
        case 4: maxDepth = 6   // Hard
        default: maxDepth = (size.dimension == 3 && mode == .classic) ? 9 : 6 // Super Hard
        }

        let ranked = rankMoves(
            board: board,
            candidates: candidates,
            size: size,
            mode: mode,
            botPiece: botPiece,
            humanPiece: humanPiece,
            maxDepth: maxDepth
        )

        guard let top = ranked.first else { return candidates.randomElement() }

        // Always take an immediate winning move if available
        if top.isImmediateWin {
            return top.index
        }

        // Level 2 (Normal): 45% chance to pick a random candidate instead of top ranked
        if level == 2 && Int.random(in: 1...100) <= 45 {
            return candidates.randomElement()
        }

        // Level 3 (Medium): 25% chance to pick among top 3 moves
        if level == 3 && ranked.count >= 2 && Int.random(in: 1...100) <= 25 {
            let pool = Array(ranked.prefix(min(3, ranked.count)))
            return pool.randomElement()?.index ?? top.index
        }

        // Level 4 (Hard): 15% chance to pick the 2nd-best move when safe
        if level == 4 && ranked.count >= 2 && Int.random(in: 1...100) <= 15 {
            return ranked[1].index
        }

        // Level 5 (Super Hard): Plays like a fierce human master—punishes mistakes immediately,
        // yet has a subtle ~12% human-like variance on non-critical moves so clever traps can beat it.
        if level >= 5 && ranked.count >= 2 && !top.isForcedDefense && Int.random(in: 1...100) <= 12 {
            return ranked[1].index
        }

        return top.index
    }

    // MARK: - Move Ranking & Alpha-Beta Search

    private struct ScoredMove {
        let index: Int
        let score: Int
        let isImmediateWin: Bool
        let isForcedDefense: Bool
    }

    private static func rankMoves(
        board: [String],
        candidates: [Int],
        size: BoardSize,
        mode: GameMode,
        botPiece: String,
        humanPiece: String,
        maxDepth: Int
    ) -> [ScoredMove] {
        let n = size.dimension
        let center = (n / 2) * n + (n / 2)
        let corners: Set<Int> = [0, n - 1, (n - 1) * n, n * n - 1]

        // Filter candidates to active neighborhood on large boards (8x8, 12x12, 15x15) for fast search
        let focusedCandidates = filterActiveZone(candidates: candidates, board: board, dimension: n)

        var results: [ScoredMove] = []
        for idx in focusedCandidates {
            var nextBoard = board
            nextBoard[idx] = botPiece

            let directWin = didWin(board: nextBoard, size: size, mode: mode, lastToken: botPiece)
            if directWin {
                results.append(ScoredMove(index: idx, score: 100_000, isImmediateWin: true, isForcedDefense: false))
                continue
            }

            // Check if this move blocks an immediate human win
            var humanTest = board
            humanTest[idx] = humanPiece
            let blocksHumanWin = didWin(board: humanTest, size: size, mode: mode, lastToken: humanPiece)

            var score = alphaBeta(
                board: &nextBoard,
                depth: maxDepth - 1,
                alpha: -90_000,
                beta: 90_000,
                isBotTurn: false,
                size: size,
                mode: mode,
                botPiece: botPiece,
                humanPiece: humanPiece
            )

            // Positional tie-breakers (Center > Corners > Edges)
            if idx == center { score += 14 }
            else if corners.contains(idx) { score += 8 }
            if blocksHumanWin { score += 45 }

            results.append(ScoredMove(
                index: idx,
                score: score,
                isImmediateWin: false,
                isForcedDefense: blocksHumanWin
            ))
        }

        return results.sorted { $0.score > $1.score }
    }

    private static func alphaBeta(
        board: inout [String],
        depth: Int,
        alpha: Int,
        beta: Int,
        isBotTurn: Bool,
        size: BoardSize,
        mode: GameMode,
        botPiece: String,
        humanPiece: String
    ) -> Int {
        if didWin(board: board, size: size, mode: mode, lastToken: botPiece) {
            return 10_000 + depth * 100
        }
        if didWin(board: board, size: size, mode: mode, lastToken: humanPiece) {
            return -10_000 - depth * 100
        }

        let moves = legalMoves(board: board, size: size, mode: mode)
        if moves.isEmpty || depth <= 0 {
            return evaluateHeuristic(board: board, size: size, mode: mode, botPiece: botPiece, humanPiece: humanPiece)
        }

        let focused = filterActiveZone(candidates: moves, board: board, dimension: size.dimension)
        var alpha = alpha
        var beta = beta

        if isBotTurn {
            var best = -90_000
            for idx in focused {
                board[idx] = botPiece
                let val = alphaBeta(
                    board: &board,
                    depth: depth - 1,
                    alpha: alpha,
                    beta: beta,
                    isBotTurn: false,
                    size: size,
                    mode: mode,
                    botPiece: botPiece,
                    humanPiece: humanPiece
                )
                board[idx] = ""
                best = max(best, val)
                alpha = max(alpha, val)
                if beta <= alpha { break }
            }
            return best
        } else {
            var best = 90_000
            for idx in focused {
                board[idx] = humanPiece
                let val = alphaBeta(
                    board: &board,
                    depth: depth - 1,
                    alpha: alpha,
                    beta: beta,
                    isBotTurn: true,
                    size: size,
                    mode: mode,
                    botPiece: botPiece,
                    humanPiece: humanPiece
                )
                board[idx] = ""
                best = min(best, val)
                beta = min(beta, val)
                if beta <= alpha { break }
            }
            return best
        }
    }

    // MARK: - Board Rules, Threats & Helpers

    private static func legalMoves(board: [String], size: BoardSize, mode: GameMode) -> [Int] {
        let n = size.dimension
        if mode == .gravityDrop {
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

    private static func filterActiveZone(candidates: [Int], board: [String], dimension n: Int) -> [Int] {
        guard n >= 8 else { return candidates }
        let occupied = board.indices.filter { !board[$0].isEmpty }
        if occupied.isEmpty {
            let mid = (n / 2) * n + (n / 2)
            return candidates.contains(mid) ? [mid] : Array(candidates.prefix(6))
        }

        let near = candidates.filter { idx in
            let r = idx / n
            let c = idx % n
            return occupied.contains { occ in
                abs((occ / n) - r) <= 2 && abs((occ % n) - c) <= 2
            }
        }
        return near.isEmpty ? Array(candidates.prefix(12)) : Array(near.prefix(18))
    }

    private static func immediateBlockMove(
        board: [String],
        candidates: [Int],
        size: BoardSize,
        mode: GameMode,
        botPiece: String,
        humanPiece: String
    ) -> Int? {
        for idx in candidates {
            var copy = board
            copy[idx] = humanPiece
            if didWin(board: copy, size: size, mode: mode, lastToken: humanPiece) {
                return idx
            }
        }
        return nil
    }

    private static func didWin(board: [String], size: BoardSize, mode: GameMode, lastToken: String) -> Bool {
        let otherToken = lastToken == "X" ? "O" : "X"
        if mode == .inverse {
            return hasLine(board: board, size: size, token: otherToken)
        }
        return hasLine(board: board, size: size, token: lastToken)
    }

    private static func hasLine(board: [String], size: BoardSize, token: String) -> Bool {
        let n = size.dimension
        let target = size.winLength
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
                        private static func evaluateHeuristic(
                        board: [String],
                        size: BoardSize,
                        mode: GameMode,
                        botPiece: String,
                        humanPiece: String
                        ) -> Int {
                        let n = size.dimension
                        let target = size.winLength
                        let dirs = [(0, 1), (1, 0), (1, 1), (1, -1)]
                        let sign = (mode == .inverse) ? -1 : 1
                        var total = 0
                        for r in 0..<n {
                        for c in 0..<n {
                        for (dr, dc) in dirs {
                        var botCount = 0
                        var humanCount = 0
                        var valid = true
                        for step in 0..<target {
                        let nr = r + dr * step
                        let nc = c + dc * step
                        guard nr >= 0, nr < n, nc >= 0, nc < n else {
                        valid = false
                        break
                        }
                        let cell = board[nr * n + nc]
                        if cell == botPiece { botCount += 1 }
                        else if cell == humanPiece { humanCount += 1 }
                        }
                        guard valid else { continue }
                        if botCount > 0 && humanCount == 0 {
                        total += botCount * botCount * 12
                        } else if humanCount > 0 && botCount == 0 {
                        total -= humanCount * humanCount * 14
                        }
                        }
                        }
                        }
                        return total * sign
                        }
                        }
