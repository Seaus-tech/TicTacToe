import Foundation

struct AILogic {
    // Compatibility wrapper for callers that pass board without explicit size/queue
    static func computeMove(
        board: [String],
        level: Int,
        aiPiece: String,
        gameMode: GameMode
    ) -> Int? {
        let size = BoardSize(rawValue: Int(Double(board.count).squareRoot())) ?? .three
        let humanPiece = aiPiece == "X" ? "O" : "X"
        return chooseMove(
            board: board,
            size: size,
            botPiece: aiPiece,
            humanPiece: humanPiece,
            level: level,
            mode: gameMode,
            quantumQueue: []
        )
    }

    static func chooseMove(
        board: [String],
        size: BoardSize,
        botPiece: String,
        humanPiece: String,
        level: Int,
        mode: GameMode,
        quantumQueue: [Int] = []
    ) -> Int? {
        let valid = BoardRules.validMoves(board: board, size: size, mode: mode)
        guard !valid.isEmpty else { return nil }
        if valid.count == 1 { return valid[0] }

        let isQuantum = mode.rawValue.lowercased().contains("quantum")
        let isInverse = mode == .inverse

        // 1. Opening Book: strong center / near-center control on Level 3+
        if board.allSatisfy({ $0.isEmpty }) {
            return openingMove(size: size, valid: valid, level: level, mode: mode)
        }

        // 2. Level 1 (Easy): Playful beginner bot for kids
        if level <= 1 {
            if !isInverse, Int.random(in: 0..<100) < 20,
               let block = findImmediateLineMove(
                board: board,
                size: size,
                token: humanPiece,
                candidates: valid,
                isQuantum: isQuantum,
                quantumQueue: quantumQueue
               ) {
                return block
            }
            return valid.randomElement()
        }

        // 3. Inverse (Misere) Mode: Making a line loses!
        if isInverse {
            return chooseInverseMove(
                board: board,
                size: size,
                botPiece: botPiece,
                humanPiece: humanPiece,
                valid: valid,
                level: level
            )
        }

        // 4. Instant Win Check (Levels 2+)
        if let winMove = findImmediateLineMove(
            board: board,
            size: size,
            token: botPiece,
            candidates: valid,
            isQuantum: isQuantum,
            quantumQueue: quantumQueue
        ) {
            return winMove
        }

        // 5. Instant Block Check (Levels 2+)
        if let blockMove = findImmediateLineMove(
            board: board,
            size: size,
            token: humanPiece,
            candidates: valid,
            isQuantum: isQuantum,
            quantumQueue: quantumQueue
        ) {
            if level >= 3 || Int.random(in: 0..<100) < 75 {
                return blockMove
            }
        }

        // 6. Exact / Deep Alpha-Beta Minimax for 3x3 (Levels 4-5) & 4x4 (Level 5)
        if (size == .three && level >= 4) || (size == .four && level >= 5 && !BoardRules.isGravityLike(mode)) {
            let depth = size == .three ? (level >= 5 ? 9 : 5) : 4
            return bestMinimaxMove(
                board: board,
                size: size,
                botPiece: botPiece,
                humanPiece: humanPiece,
                valid: valid,
                mode: mode,
                isQuantum: isQuantum,
                quantumQueue: quantumQueue,
                maxDepth: depth
            )
        }

        // 7. Threat-Space Search & Heuristic Evaluation (All Large Grids 4x4-15x15 & Level 2-3)
        return bestThreatSpaceMove(
            board: board,
            size: size,
            botPiece: botPiece,
            humanPiece: humanPiece,
            valid: valid,
            level: level,
            mode: mode,
            isQuantum: isQuantum,
            quantumQueue: quantumQueue
        )
    }

    // MARK: - Board Simulation (Supports Quantum Fading)

    private static func simulateMove(
        board: [String],
        quantumQueue: [Int],
        move: Int,
        token: String,
        size: BoardSize,
        isQuantum: Bool
    ) -> (board: [String], queue: [Int]) {
        var nextBoard = board
        var nextQueue = quantumQueue

        nextBoard[move] = token
        if isQuantum {
            nextQueue.append(move)
            let maxActive = max(5, size.winLength * 2 - 1)
            if nextQueue.count > maxActive {
                let oldest = nextQueue.removeFirst()
                if oldest != move {
                    nextBoard[oldest] = ""
                }
            }
        }
        return (nextBoard, nextQueue)
    }

    // MARK: - Opening Book

    private static func openingMove(size: BoardSize, valid: [Int], level: Int, mode: GameMode) -> Int? {
        let n = size.dimension
        let centerCol = n / 2

        if BoardRules.isGravityLike(mode) {
            if level >= 3, valid.contains(where: { $0 % n == centerCol }) {
                return valid.first { $0 % n == centerCol }
            }
            return valid.randomElement()
        }

        let center = (n / 2) * n + (n / 2)
        if level >= 3 && valid.contains(center) {
            return center
        }
        return valid.randomElement()
    }

    // MARK: - Immediate Line Completion

    private static func findImmediateLineMove(
        board: [String],
        size: BoardSize,
        token: String,
        candidates: [Int],
        isQuantum: Bool,
        quantumQueue: [Int]
    ) -> Int? {
        for move in candidates {
            let sim = simulateMove(
                board: board,
                quantumQueue: quantumQueue,
                move: move,
                token: token,
                size: size,
                isQuantum: isQuantum
            )
            if let line = BoardRules.winningLine(board: sim.board, size: size),
               sim.board[line[0]] == token {
                return move
            }
        }
        return nil
    }

    // MARK: - Inverse (Misere) Mode Strategy

    private static func chooseInverseMove(
        board: [String],
        size: BoardSize,
        botPiece: String,
        humanPiece: String,
        valid: [Int],
        level: Int
    ) -> Int? {
        let safeMoves = valid.filter { move in
            var copy = board
            copy[move] = botPiece
            return BoardRules.winningLine(board: copy, size: size) == nil
        }

        let pool = safeMoves.isEmpty ? valid : safeMoves
        if level <= 2 || pool.count == 1 {
            return pool.randomElement()
        }

        // Evaluate candidate moves by how tightly they trap the opponent
        var bestMove = pool[0]
        var lowestOpponentSafeReplies = Int.max

        let samplePool = pool.count > 28 ? Array(pool.shuffled().prefix(28)) : pool
        for move in samplePool {
            var copy = board
            copy[move] = botPiece
            let nextValid = BoardRules.validMoves(board: copy, size: size, mode: .inverse)
            let safeReplies = nextValid.filter { reply in
                var replyCopy = copy
                replyCopy[reply] = humanPiece
                return BoardRules.winningLine(board: replyCopy, size: size) == nil
            }
            if safeReplies.count < lowestOpponentSafeReplies {
                lowestOpponentSafeReplies = safeReplies.count
                bestMove = move
            }
        }
        return bestMove
    }

    // MARK: - Alpha-Beta Minimax (3x3 & 4x4)

    private static func bestMinimaxMove(
        board: [String],
        size: BoardSize,
        botPiece: String,
        humanPiece: String,
        valid: [Int],
        mode: GameMode,
        isQuantum: Bool,
        quantumQueue: [Int],
        maxDepth: Int
    ) -> Int? {
        var bestScore = Int.min
        var bestMove = valid[0]

        let ordered = orderMovesByCenter(valid, size: size)

        for move in ordered {
            let sim = simulateMove(
                board: board,
                quantumQueue: quantumQueue,
                move: move,
                token: botPiece,
                size: size,
                isQuantum: isQuantum
            )
            let score = minimax(
                board: sim.board,
                quantumQueue: sim.queue,
                size: size,
                depth: 1,
                maxDepth: maxDepth,
                isMaximizing: false,
                botPiece: botPiece,
                humanPiece: humanPiece,
                alpha: Int.min,
                beta: Int.max,
                mode: mode,
                isQuantum: isQuantum
            )
            if score > bestScore {
                bestScore = score
                bestMove = move
            }
        }
        return bestMove
    }

    private static func minimax(
        board: [String],
        quantumQueue: [Int],
        size: BoardSize,
        depth: Int,
        maxDepth: Int,
        isMaximizing: Bool,
        botPiece: String,
        humanPiece: String,
        alpha: Int,
        beta: Int,
        mode: GameMode,
        isQuantum: Bool
    ) -> Int {
        if let line = BoardRules.winningLine(board: board, size: size) {
            let winner = board[line[0]]
            return winner == botPiece ? (10_000 - depth * 10) : (depth * 10 - 10_000)
        }

        let valid = BoardRules.validMoves(board: board, size: size, mode: mode)
        if valid.isEmpty || depth >= maxDepth {
            return staticBoardEvaluation(board: board, size: size, botPiece: botPiece, humanPiece: humanPiece)
        }

        var alpha = alpha
        var beta = beta
        let ordered = orderMovesByCenter(valid, size: size)

        if isMaximizing {
            var maxEval = Int.min
            for move in ordered {
                let sim = simulateMove(
                board: board,
                quantumQueue: quantumQueue,
                move: move,
                token: botPiece,
                size: size,
                isQuantum: isQuantum
                )
                let eval = minimax(
                board: sim.board,
                quantumQueue: sim.queue,
                size: size,
                depth: depth + 1,
                maxDepth: maxDepth,
                isMaximizing: false,
                botPiece: botPiece,
                humanPiece: humanPiece,
                alpha: alpha,
                beta: beta,
                mode: mode,
                isQuantum: isQuantum
                )
                maxEval = max(maxEval, eval)
                alpha = max(alpha, eval)
                if beta <= alpha { break }
                }
                return maxEval
                } else {
                var minEval = Int.max
                for move in ordered {
                let sim = simulateMove(
                board: board,
                quantumQueue: quantumQueue,
                move: move,
                token: humanPiece,
                size: size,
                isQuantum: isQuantum
                )
                let eval = minimax(
                board: sim.board,
                quantumQueue: sim.queue,
                size: size,
                depth: depth + 1,
                maxDepth: maxDepth,
                isMaximizing: true,
                botPiece: botPiece,
                humanPiece: humanPiece,
                alpha: alpha,
                beta: beta,
                mode: mode,
                isQuantum: isQuantum
                )
                minEval = min(minEval, eval)
                beta = min(beta, eval)
                if beta <= alpha { break }
                }
                return minEval
                }
                }
                private static func orderMovesByCenter(_ moves: [Int], size: BoardSize) -> [Int] {
                let n = size.dimension
                let center = Double(n - 1) / 2.0
                return moves.sorted { a, b in
                let distA = abs(Double(a / n) - center) + abs(Double(a % n) - center)
                let distB = abs(Double(b / n) - center) + abs(Double(b % n) - center)
                return distA < distB
                }
                }
                private static func staticBoardEvaluation(board: [String], size: BoardSize, botPiece: String, humanPiece: String) -> Int {
                let n = size.dimension
                let target = size.winLength
                let directions = [(0, 1), (1, 0), (1, 1), (1, -1)]
                var score = 0
                for row in 0..<n {
                for col in 0..<n {
                for (dr, dc) in directions {
                let endRow = row + dr * (target - 1)
                let endCol = col + dc * (target - 1)
                guard endRow >= 0, endRow < n, endCol >= 0, endCol < n else { continue }
                var botCount = 0
                var humanCount = 0
                for step in 0..<target {
                let cell = board[(row + dr * step) * n + (col + dc * step)]
                if cell == botPiece { botCount += 1 }
                else if cell == humanPiece { humanCount += 1 }
                }
                if botCount > 0 && humanCount == 0 {
                score += botCount * botCount * 12
                } else if humanCount > 0 && botCount == 0 {
                score -= humanCount * humanCount * 14
                }
                }
                }
                }
                return score
                }
                // MARK: - Threat-Space Search & Fork Engine (4x4 to 15x15)
                private static func bestThreatSpaceMove(
                board: [String],
                size: BoardSize,
                botPiece: String,
                humanPiece: String,
                valid: [Int],
                level: Int,
                mode: GameMode,
                isQuantum: Bool,
                quantumQueue: [Int]
                ) -> Int? {
                let candidates = prunedCandidates(board: board, size: size, valid: valid, mode: mode)
                let n = size.dimension
                let center = Double(n - 1) / 2.0
                var scored: [(move: Int, score: Double)] = []
                scored.reserveCapacity(candidates.count)
                for move in candidates {
                let attack = evaluateCellThreat(board: board, size: size, index: move, token: botPiece)
                let defend = evaluateCellThreat(board: board, size: size, index: move, token: humanPiece)
                let row = Double(move / n)
                let col = Double(move % n)
                let dist = abs(row - center) + abs(col - center)
                let centerBonus = max(0, (Double(n) - dist) * 1.8)
                let defenseMultiplier: Double = level >= 5 ? 1.22 : (level == 4 ? 1.10 : 1.0)
                let noise: Double = {
                switch level {
                case 2: return Double.random(in: -55...55)
                case 3: return Double.random(in: -16...16)
                default: return 0
                }
                }()
                let total = attack + (defend * defenseMultiplier) + centerBonus + noise
                scored.append((move, total))
                }
                scored.sort { $0.score > $1.score }
                // On Medium (3), Hard (4), and Super Hard (5), run 2-ply tactical verification on top candidates
                if level >= 3 {
                let beamWidth = level >= 5 ? 8 : (level == 4 ? 5 : 3)
                let topCandidates = scored.prefix(beamWidth)
                var bestVerifiedMove = topCandidates.first?.move ?? valid[0]
                var bestVerifiedScore = -Double.infinity
                for entry in topCandidates {
                let sim = simulateMove(
                board: board,
                quantumQueue: quantumQueue,
                move: entry.move,
                token: botPiece,
                size: size,
                isQuantum: isQuantum
                )
                let nextValid = BoardRules.validMoves(board: sim.board, size: size, mode: mode)
                var verifiedScore = entry.score
                // Penalize moves that allow the human to win on their very next turn
                if findImmediateLineMove(
                board: sim.board,
                size: size,
                token: humanPiece,
                candidates: nextValid,
                isQuantum: isQuantum,
                quantumQueue: sim.queue
                ) != nil {
                verifiedScore -= 90_000
                } else if level >= 4 {
                // Reward moves that create an unstoppable threat on the bot's following turn
                if findImmediateLineMove(
                board: sim.board,
                size: size,
                token: botPiece,
                candidates: nextValid,
                isQuantum: isQuantum,
                quantumQueue: sim.queue
                ) != nil {
                verifiedScore += 22_000
                }
                }
                if verifiedScore > bestVerifiedScore {
                bestVerifiedScore = verifiedScore
                bestVerifiedMove = entry.move
                }
                }
                return bestVerifiedMove
                }
                return scored.first?.move ?? valid.randomElement()
                }
                private static func prunedCandidates(board: [String], size: BoardSize, valid: [Int], mode: GameMode) -> [Int] {
                if BoardRules.isGravityLike(mode) || size.dimension <= 4 {
                return valid
                }
                let n = size.dimension
                var occupied: [(Int, Int)] = []
                for idx in board.indices where !board[idx].isEmpty {
                occupied.append((idx / n, idx % n))
                }
                guard !occupied.isEmpty else { return valid }
                let nearby = valid.filter { idx in
                let r = idx / n
                let c = idx % n
                return occupied.contains { abs($0.0 - r) <= 2 && abs($0.1 - c) <= 2 }
                }
                return nearby.isEmpty ? valid : nearby
                }
                private static func evaluateCellThreat(board: [String], size: BoardSize, index: Int, token: String) -> Double {
                let n = size.dimension
                let target = size.winLength
                let row = index / n
                let col = index % n
                let directions = [
                (0, 1),   // Horizontal
                (1, 0),   // Vertical
                (1, 1),   // Diagonal down-right
                (1, -1)   // Diagonal down-left
                ]
                var totalScore: Double = 0
                var strongThreats = 0
                var openMediumThreats = 0
                for (dr, dc) in directions {
                var count = 1
                var openEnds = 0
                var spaceAvailable = 1
                // Forward scan
                var step = 1
                while step < target {
                let r = row + dr * step
                let c = col + dc * step
                guard r >= 0, r < n, c >= 0, c < n else { break }
                let cell = board[r * n + c]
                if cell == token {
                count += 1
                spaceAvailable += 1
                step += 1
                } else if cell.isEmpty {
                openEnds += 1
                // Count remaining empty space along this ray up to target
                var look = step
                while look < target {
                let lr = row + dr * look
                let lc = col + dc * look
                guard lr >= 0, lr < n, lc >= 0, lc < n else { break }
                let lCell = board[lr * n + lc]
                if lCell.isEmpty || lCell == token {
                spaceAvailable += 1
                look += 1
                } else {
                break
                }
                }
                break
                } else {
                break
                }
                }
                // Backward scan
                step = 1
                while step < target {
                let r = row - dr * step
                let c = col - dc * step
                guard r >= 0, r < n, c >= 0, c < n else { break }
                let cell = board[r * n + c]
                if cell == token {
                count += 1
                spaceAvailable += 1
                step += 1
                } else if cell.isEmpty {
                openEnds += 1
                var look = step
                while look < target {
                let lr = row - dr * look
                let lc = col - dc * look
                guard lr >= 0, lr < n, lc >= 0, lc < n else { break }
                let lCell = board[lr * n + lc]
                if lCell.isEmpty || lCell == token {
                spaceAvailable += 1
                look += 1
                } else {
                break
                }
                }
                break
                } else {
                break
                }
                }
                // Ignore dead lines that don't have enough room to reach winLength
                guard spaceAvailable >= target else { continue }
                if count >= target {
                totalScore += 150_000
                } else if openEnds > 0 {
                let ratio = Double(count) / Double(target)
                let openMultiplier = openEnds == 2 ? 2.8 : 1.0
                totalScore += pow(ratio, 3.3) * 5_000 * openMultiplier
                if count >= target - 1 {
                strongThreats += 1
                } else if count >= target - 2 && openEnds == 2 {
                openMediumThreats += 1
                }
                }
                }
                // Double-threat (fork) bonuses
                if strongThreats >= 2 {
                totalScore += 28_000
                } else if strongThreats >= 1 && openMediumThreats >= 1 {
                totalScore += 14_000
                } else if openMediumThreats >= 2 {
                totalScore += 6_500
                }
                return totalScore
                }
                }
