import Foundation

enum BoardSize: Int, CaseIterable, Identifiable, Codable {
    case three = 3
    case four = 4
    case five = 5
    case eight = 8
    case twelve = 12
    case fifteen = 15

    var id: Int { rawValue }

    var dimension: Int { rawValue }

    var cellCount: Int { dimension * dimension }

    var winLength: Int {
        switch self {
        case .three: return 3
        case .four: return 4
        case .five: return 5
        case .eight: return 8
        case .twelve, .fifteen: return 5
        }
    }

    var title: String {
        String(dimension) + "×" + String(dimension)
    }

    var subtitle: String {
        switch self {
        case .three: return "3×3 (3 in a row)"
        case .four: return "4×4 (4 in a row)"
        case .five: return "5×5 (5 in a row)"
        case .eight: return "8×8 (8 in a row)"
        case .twelve: return "12×12 (5 in a row)"
        case .fifteen: return "15×15 (5 in a row)"
        }
    }

    static var watchSizes: [BoardSize] {
        [.three, .four]
    }
}

enum BoardRules {
    static func isGravityLike(_ mode: GameMode) -> Bool {
        mode == .gravityDrop
    }

    static func winningLine(board: [String], size: BoardSize) -> [Int]? {
        let n = size.dimension
        let target = size.winLength
        guard board.count == n * n else { return nil }

        let directions = [
            (0, 1),   // Horizontal
            (1, 0),   // Vertical
            (1, 1),   // Diagonal down-right
            (1, -1)   // Diagonal down-left
        ]

        for row in 0..<n {
            for col in 0..<n {
                let token = board[row * n + col]
                guard !token.isEmpty else { continue }

                for (dr, dc) in directions {
                    let endRow = row + dr * (target - 1)
                    let endCol = col + dc * (target - 1)
                    guard endRow >= 0, endRow < n, endCol >= 0, endCol < n else { continue }

                    var line: [Int] = []
                    line.reserveCapacity(target)
                    var matched = true

                    for step in 0..<target {
                        let idx = (row + dr * step) * n + (col + dc * step)
                        if board[idx] == token {
                            line.append(idx)
                        } else {
                            matched = false
                            break
                        }
                    }

                    if matched {
                        return line
                    }
                }
            }
        }
        return nil
    }

    static func gravityLandingIndex(for tappedIndex: Int, board: [String], size: BoardSize) -> Int? {
        let n = size.dimension
        let col = tappedIndex % n
        for row in stride(from: n - 1, through: 0, by: -1) {
            let idx = row * n + col
            if board[idx].isEmpty {
                return idx
            }
        }
        return nil
    }

    static func validMoves(board: [String], size: BoardSize, mode: GameMode) -> [Int] {
        if isGravityLike(mode) {
            let n = size.dimension
            var moves: [Int] = []
            for col in 0..<n {
                if let landing = gravityLandingIndex(for: col, board: board, size: size) {
                    moves.append(landing)
                }
            }
            return moves
        }
        return board.indices.filter { board[$0].isEmpty }
    }
}
