//
//  ChaosPowerUp.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/17/26.
//


import Foundation
import SwiftUI
import Combine

// ============================================================================
// MARK: - 1. Chaos Power-Ups (Swap, 2x2 Bomb, Shield) & Fog of War
// ============================================================================

enum ChaosPowerUp: String, CaseIterable, Identifiable, Codable {
    case swap = "Swap"
    case bomb = "2×2 Bomb"
    case shield = "Shield"
    case freeze = "Freeze"
    case ghost = "Ghost"
    case recall = "Recall"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .swap:   return "arrow.triangle.2.circlepath"
        case .bomb:   return "flame.circle.fill"
        case .shield: return "shield.lefthalf.filled"
        case .freeze: return "snowflake"
        case .ghost:  return "eye.slash.fill"
        case .recall: return "arrow.uturn.backward.circle.fill"
        }
    }

    var cost: Int {
        switch self {
        case .shield: return 2
        case .recall: return 2
        case .freeze: return 3
        case .swap:   return 3
        case .ghost:  return 3
        case .bomb:   return 4
        }
    }

    var description: String {
        switch self {
        case .swap:   return "Flip one opponent piece into your own."
        case .bomb:   return "Blast a 2×2 area clear (ignores shielded cells)."
        case .shield: return "Lock one of your pieces against swaps, bombs, and fading."
        case .freeze: return "Skip the opponent's next energy gain — they earn nothing next turn."
        case .ghost:  return "Place a decoy on any empty cell; it blocks that cell for one round."
        case .recall: return "Return your last placed piece to hand and replay a fresh move."
        }
    }
}

struct ChaosArenaState {
    var energyX: Int = 1
    var energyO: Int = 1
    var shieldedCells: Set<Int> = Set()
    var armedPowerUp: ChaosPowerUp? = nil

    // Freeze: which token is frozen (skips energy gain next turn)
    var frozenToken: String? = nil
    // Ghost: cells occupied by decoys — { cell: ownerToken }
    var ghostCells: [Int: String] = [:]

    mutating func awardTurnEnergy(for token: String) {
        // A frozen player earns nothing this turn; clear the freeze after
        if frozenToken == token {
            frozenToken = nil
            return
        }
        if token == "X" {
            energyX = min(6, energyX + 1)
        } else {
            energyO = min(6, energyO + 1)
        }
    }

    /// Call at the start of each turn to expire ghosts placed by the acting
    /// token's *opponent* (they last one full round = opponent's next turn).
    mutating func expireGhosts(for actingToken: String) {
        let opponent = actingToken == "X" ? "O" : "X"
        ghostCells = ghostCells.filter { $0.value != opponent }
    }

    func energy(for token: String) -> Int {
        token == "X" ? energyX : energyO
    }

    mutating func spend(_ powerUp: ChaosPowerUp, for token: String) {
        if token == "X" {
            energyX = max(0, energyX - powerUp.cost)
        } else {
            energyO = max(0, energyO - powerUp.cost)
        }
        armedPowerUp = nil
    }

    mutating func apply(
        _ powerUp: ChaosPowerUp,
        at index: Int,
        board: inout [String],
        dimension: Int,
        currentToken: String
    ) -> Bool {
        let opponent = currentToken == "X" ? "O" : "X"
        guard energy(for: currentToken) >= powerUp.cost else { return false }

        switch powerUp {
        case .swap:
            guard board.indices.contains(index),
                  board[index] == opponent,
                  !shieldedCells.contains(index) else { return false }
            board[index] = currentToken
            spend(powerUp, for: currentToken)
            return true

        case .shield:
            guard board.indices.contains(index),
                  board[index] == currentToken,
                  !shieldedCells.contains(index) else { return false }
            shieldedCells.insert(index)
            spend(powerUp, for: currentToken)
            return true

        case .bomb:
            let baseRow = index / dimension
            let baseCol = index % dimension
            var clearedAny = false
            for dr in 0...1 {
                for dc in 0...1 {
                    let r = baseRow + dr
                    let c = baseCol + dc
                    guard r < dimension, c < dimension else { continue }
                    let target = r * dimension + c
                    if !board[target].isEmpty && !shieldedCells.contains(target) {
                        board[target] = ""
                        clearedAny = true
                    }
                }
            }
            guard clearedAny else { return false }
            spend(powerUp, for: currentToken)
            return true

        case .freeze:
            // Target must be an empty cell (tapped anywhere to trigger) —
            // the effect is on the opponent, not on a specific cell.
            // We use `index` as a dummy tap; just apply the freeze.
            guard frozenToken == nil else { return false }  // already frozen
            frozenToken = opponent
            spend(powerUp, for: currentToken)
            return true

        case .ghost:
            // Place a decoy on the tapped empty cell; it blocks that cell
            // for the opponent's next turn, then expires.
            guard board.indices.contains(index),
                  board[index].isEmpty,
                  ghostCells[index] == nil else { return false }
            ghostCells[index] = currentToken
            spend(powerUp, for: currentToken)
            return true

        case .recall:
            // Return the current player's most recently placed piece to hand
            // so they can replay a move. The index parameter is ignored here;
            // GameViewModel calls this before scheduling a new tap.
            // We just clear the armed power-up and signal success — the
            // actual board mutation is handled in GameViewModel.applyRecall().
            spend(powerUp, for: currentToken)
            return true
        }
    }

    /// Returns visible cell indices in Fog of War mode (within 2 squares of any friendly piece).
    static func visibleIndices(board: [String], dimension: Int, viewerToken: String) -> Set<Int> {
        var visible: Set<Int> = []
        let friendlyCells = board.indices.filter { board[$0] == viewerToken }
        if friendlyCells.isEmpty {
            // Reveal center 3x3 before first piece is placed
            let mid = dimension / 2
            for r in max(0, mid - 1)...min(dimension - 1, mid + 1) {
                for c in max(0, mid - 1)...min(dimension - 1, mid + 1) {
                    visible.insert(r * dimension + c)
                }
            }
            return visible
        }

        for idx in friendlyCells {
            let r0 = idx / dimension
            let c0 = idx % dimension
            for r in max(0, r0 - 2)...min(dimension - 1, r0 + 2) {
                for c in max(0, c0 - 2)...min(dimension - 1, c0 + 2) {
                    visible.insert(r * dimension + c)
                }
            }
        }
        return visible
    }
}
struct ChaosBotAction {
    let powerUp: ChaosPowerUp
    let targetIndex: Int
}

enum ChaosBotPlanner {
    /// Decides if the bot should unleash a power-up BEFORE placing a normal piece (e.g., Swap for an instant win or Bomb an imminent threat).
    static func preMovePowerUp(
        board: [String],
        state: ChaosArenaState,
        size: BoardSize,
        gameMode: GameMode,
        botPiece: String,
        humanPiece: String,
        level: Int
    ) -> ChaosBotAction? {
        guard level >= 2 else { return nil }
        let n = size.dimension
        let energy = state.energy(for: botPiece)

        // 1. Check if Swapping an unshielded human piece wins immediately
        if energy >= ChaosPowerUp.swap.cost {
            for idx in board.indices where board[idx] == humanPiece && !state.shieldedCells.contains(idx) {
                var test = board
                test[idx] = botPiece
                if hasWinningLine(board: test, size: size, mode: gameMode, token: botPiece) {
                    return ChaosBotAction(powerUp: .swap, targetIndex: idx)
                }
            }
        }

        // 2. Hard / Super Hard: If human has an immediate winning threat on an unshielded cell, Bomb it!
        if level >= 4 && energy >= ChaosPowerUp.bomb.cost {
            for idx in board.indices where board[idx].isEmpty {
                var threatTest = board
                threatTest[idx] = humanPiece
                if hasWinningLine(board: threatTest, size: size, mode: gameMode, token: humanPiece) {
                    // Find an adjacent unshielded human piece to blast with a 2x2 Bomb
                    let r0 = idx / n
                    let c0 = idx % n
                    for dr in -1...1 {
                        for dc in -1...1 {
                            let r = r0 + dr
                            let c = c0 + dc
                            guard r >= 0, r < n, c >= 0, c < n else { continue }
                            let anchor = r * n + c
                            if containsUnshieldedHumanPieceIn2x2(anchor: anchor, board: board, dimension: n, humanPiece: humanPiece, shielded: state.shieldedCells) {
                                return ChaosBotAction(powerUp: .bomb, targetIndex: anchor)
                            }
                        }
                    }
                }
            }
        }

        // 3. Super Hard: Strategic Swap on center or key human anchor when at 5+ energy
        if level >= 5 && energy >= 5 {
            let center = (n / 2) * n + (n / 2)
            if board.indices.contains(center),
               board[center] == humanPiece,
               !state.shieldedCells.contains(center) {
                return ChaosBotAction(powerUp: .swap, targetIndex: center)
            }
        }

        // 4. Medium+: Freeze the human when they're on a streak (energy > 4)
        //    and the bot has enough energy — deny them their next energy gain.
        if level >= 3 &&
           energy >= ChaosPowerUp.freeze.cost &&
           state.frozenToken == nil &&
           state.energy(for: humanPiece) >= 4 {
            // Use index 0 as a dummy target (Freeze ignores the cell index)
            return ChaosBotAction(powerUp: .freeze, targetIndex: 0)
        }

        // 5. Hard+: Place a Ghost decoy on the cell that would give the human
        //    an immediate win next turn, blocking it for one round.
        if level >= 4 && energy >= ChaosPowerUp.ghost.cost {
            for idx in board.indices where board[idx].isEmpty && state.ghostCells[idx] == nil {
                var threatTest = board
                threatTest[idx] = humanPiece
                if hasWinningLine(board: threatTest, size: size, mode: gameMode, token: humanPiece) {
                    return ChaosBotAction(powerUp: .ghost, targetIndex: idx)
                }
            }
        }

        return nil
    }

    /// Decides if the bot should Shield the piece it just placed (e.g., after blocking a human two-in-a-row so the human can't Swap it!).
    static func shouldShieldPlacedCell(
        placedIndex: Int,
        boardBeforeMove: [String],
        stateAfterMove: ChaosArenaState,
        size: BoardSize,
        gameMode: GameMode,
        botPiece: String,
        humanPiece: String,
        level: Int
    ) -> Bool {
        guard level >= 3,
              stateAfterMove.energy(for: botPiece) >= ChaosPowerUp.shield.cost,
              !stateAfterMove.shieldedCells.contains(placedIndex) else {
            return false
        }

        // Check if `placedIndex` just blocked a human win
        var humanTest = boardBeforeMove
        humanTest[placedIndex] = humanPiece
        let blockedImmediateWin = hasWinningLine(board: humanTest, size: size, mode: gameMode, token: humanPiece)

        if blockedImmediateWin {
            return true
        }

        // Super Hard also shields the center square if it has surplus energy
        let n = size.dimension
        let center = (n / 2) * n + (n / 2)
        if level >= 5 && placedIndex == center && stateAfterMove.energy(for: botPiece) >= 3 {
            return true
        }

        return false
    }

    private static func containsUnshieldedHumanPieceIn2x2(
        anchor: Int,
        board: [String],
        dimension: Int,
        humanPiece: String,
        shielded: Set<Int>
    ) -> Bool {
        let r0 = anchor / dimension
        let c0 = anchor % dimension
        for dr in 0...1 {
            for dc in 0...1 {
                let r = r0 + dr
                let c = c0 + dc
                guard r < dimension, c < dimension else { continue }
                let idx = r * dimension + c
                if board[idx] == humanPiece && !shielded.contains(idx) {
                    return true
                }
            }
        }
        return false
    }

    private static func hasWinningLine(board: [String], size: BoardSize, mode: GameMode, token: String) -> Bool {
        let targetToken = (mode == .inverse) ? (token == "X" ? "O" : "X") : token
        let n = size.dimension
        let target = size.winLength
        let dirs = [(0, 1), (1, 0), (1, 1), (1, -1)]
        for r in 0..<n {
            for c in 0..<n where board[r * n + c] == targetToken {
                for (dr, dc) in dirs {
                    var count = 0
                    for step in 0..<target {
                        let nr = r + dr * step
                        let nc = c + dc * step
                        guard nr >= 0, nr < n, nc >= 0, nc < n, board[nr * n + nc] == targetToken else { break }
                        count += 1
                    }
                    if count == target { return true }
                }
            }
        }
        return false
    }
}
// ============================================================================
// MARK: - 2. Blitz Chess Clock Timer
// ============================================================================

@MainActor
final class BlitzClockManager: ObservableObject {
    @Published var isEnabled: Bool = false
    @Published var secondsPerTurn: Int = 10
    @Published var remainingSeconds: Int = 10

    var onTimeout: (() -> Void)?
    private var timerTask: Task<Void, Never>?

    func startTurn() {
        timerTask?.cancel()
        guard isEnabled else { return }
        remainingSeconds = secondsPerTurn

        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                if self.remainingSeconds > 1 {
                    self.remainingSeconds -= 1
                } else {
                    self.remainingSeconds = 0
                    self.onTimeout?()
                    break
                }
            }
        }
    }

    func stop() {
        timerTask?.cancel()
        timerTask = nil
    }
}

// ============================================================================
// MARK: - 3. Ultimate Tic-Tac-Toe (9x9 Meta-Grid Engine + View)
// ============================================================================

@MainActor
final class UltimateTicTacToeViewModel: ObservableObject {
    // 9 mini-boards, each with 9 cells
    @Published var miniBoards: [[String]] = Array(repeating: Array(repeating: "", count: 9), count: 9)
    // Status of each of the 9 macro-boards: "", "X", "O", or "D" (draw)
    @Published var macroWinners: [String] = Array(repeating: "", count: 9)
    @Published var currentToken: String = "X"
    @Published var forcedMacroIndex: Int? = nil
    @Published var overallWinner: String? = nil
    @Published var isDraw: Bool = false
    @Published var playAgainstBot: Bool = true

    func reset() {
        miniBoards = Array(repeating: Array(repeating: "", count: 9), count: 9)
        macroWinners = Array(repeating: "", count: 9)
        currentToken = "X"
        forcedMacroIndex = nil
        overallWinner = nil
        isDraw = false
    }

    func isMacroPlayable(_ macroIdx: Int) -> Bool {
        guard overallWinner == nil, !isDraw else { return false }
        guard macroWinners[macroIdx].isEmpty else { return false }
        if let forced = forcedMacroIndex {
            return forced == macroIdx
        }
        return true
    }

    func tapCell(macroIdx: Int, cellIdx: Int) {
        guard isMacroPlayable(macroIdx) else { return }
        guard miniBoards[macroIdx][cellIdx].isEmpty else { return }

        place(token: currentToken, macroIdx: macroIdx, cellIdx: cellIdx)

        if playAgainstBot && overallWinner == nil && !isDraw && currentToken == "O" {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(320))
                self?.performBotMove()
            }
        }
    }

    private func place(token: String, macroIdx: Int, cellIdx: Int) {
        miniBoards[macroIdx][cellIdx] = token
        SoundAndHaptics.shared.playPiecePlaced(isX: token == "X", isGravityDrop: false)

        if let miniWin = checkThreeInARow(miniBoards[macroIdx]) {
            macroWinners[macroIdx] = miniWin
        } else if !miniBoards[macroIdx].contains("") {
            macroWinners[macroIdx] = "D"
        }

        // Check overall macro-board victory
        let cleanMacro = macroWinners.map { ($0 == "X" || $0 == "O") ? $0 : "" }
        if let grandWinner = checkThreeInARow(cleanMacro) {
            overallWinner = grandWinner
            SoundAndHaptics.shared.playWinFanfare()
            return
        }

        if !macroWinners.contains("") {
            isDraw = true
            SoundAndHaptics.shared.playDrawTone()
            return
        }

        // Next player is sent to the macro-board matching `cellIdx` (unless already won/full)
        forcedMacroIndex = macroWinners[cellIdx].isEmpty ? cellIdx : nil
        currentToken = token == "X" ? "O" : "X"
    }

    private func performBotMove() {
        let validMacros = (0..<9).filter { isMacroPlayable($0) }
        guard !validMacros.isEmpty else { return }

        // 1. Look for an immediate mini-board win
        for m in validMacros {
            for c in 0..<9 where miniBoards[m][c].isEmpty {
                var test = miniBoards[m]
                test[c] = "O"
                if checkThreeInARow(test) == "O" {
                    place(token: "O", macroIdx: m, cellIdx: c)
                    return
                }
            }
        }

        // 2. Block an immediate mini-board loss
        for m in validMacros {
            for c in 0..<9 where miniBoards[m][c].isEmpty {
                var test = miniBoards[m]
                test[c] = "X"
                if checkThreeInARow(test) == "X" {
                    place(token: "O", macroIdx: m, cellIdx: c)
                    return
                }
            }
        }

        // 3. Pick a valid move preferring center/corners and avoiding sending X to a free choice
        var candidates: [(Int, Int)] = []
        for m in validMacros {
            for c in 0..<9 where miniBoards[m][c].isEmpty {
                candidates.append((m, c))
                }
                }
                let nonFree = candidates.filter { macroWinners[$0.1].isEmpty }
                let pool = nonFree.isEmpty ? candidates : nonFree
                if let pick = pool.randomElement() {
                place(token: "O", macroIdx: pick.0, cellIdx: pick.1)
        }
    }

    private func checkThreeInARow(_ b: [String]) -> String? {
        let lines: [[Int]] = [
            [ 0, 1, 2 ], [ 3, 4, 5 ], [ 6, 7, 8 ],
            [ 0, 3, 6 ], [ 1, 4, 7 ], [ 2, 5, 8 ],
            [ 0, 4, 8 ], [ 2, 4, 6 ]
        ]
        for line in lines {
            let vals = line.map { b[$0] }
            if let first = vals.first, !first.isEmpty, vals.allSatisfy({ $0 == first }) {
                return first
            }
        }
        return nil
    }
                }
                struct UltimateTicTacToeView: View {
                @StateObject private var ultimate = UltimateTicTacToeViewModel()
                var body: some View {
                ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                HStack(spacing: 12) {
                Text("ULTIMATE 9×9 META-GRID")
                .font(.caption.weight(.heavy))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .liquidGlassStyle(cornerRadius: 999)
                Picker("Opponent", selection: $ultimate.playAgainstBot) {
                Text("vs Bot").tag(true)
                Text("2 Players").tag(false)
                }
                .labelsHidden()
                #if !os(watchOS)
            .pickerStyle(.segmented)
            #endif
                .frame(maxWidth: 180)
                }
                Text(statusBanner)
                .font(.headline.weight(.bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .liquidGlassStyle(cornerRadius: 999)
                // 3x3 Macro-Grid of 3x3 Mini-Boards
                let macroCols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
                LazyVGrid(columns: macroCols, spacing: 8) {
                ForEach(0..<9) { macroIdx in
                macroCellView(macroIdx: macroIdx)
                }
                }
                .padding(10)
                .liquidGlassStyle(cornerRadius: 22)
                .frame(maxWidth: 440, maxHeight: 440)
                .aspectRatio(1, contentMode: .fit)
                Button {
                ultimate.reset()
                } label: {
                Label("Reset Meta-Grid", systemImage: "arrow.clockwise")
                }
                .liquidGlassButtonStyle(isProminent: true)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                }
                }
                private var statusBanner: String {
                if let winner = ultimate.overallWinner {
                return winner + " conquers the Meta-Grid!"
                }
                if ultimate.isDraw {
                return "Meta-Grid Draw!"
                }
                if let forced = ultimate.forcedMacroIndex {
                return ultimate.currentToken + "’s turn — Play in Board #" + String(forced + 1)
                }
                return ultimate.currentToken + "’s turn — Play in ANY open board!"
                }
                private func macroCellView(macroIdx: Int) -> some View {
                let state = ultimate.macroWinners[macroIdx]
                let isActiveTarget = ultimate.isMacroPlayable(macroIdx)
                let microCols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 3)
                return ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                isActiveTarget ? ApplePieceTheme.color(for: ultimate.currentToken).opacity(0.75) : Color.primary.opacity(0.12),
                lineWidth: isActiveTarget ? 2 : 1
                )
                )
                if state == "X" || state == "O" {
                Image(systemName: state == "X" ? "xmark" : "circle")
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundStyle(ApplePieceTheme.gradient(for: state))
                } else {
                LazyVGrid(columns: microCols, spacing: 3) {
                ForEach(0..<9) { cellIdx in
                let piece = ultimate.miniBoards[macroIdx][cellIdx]
                Button {
                ultimate.tapCell(macroIdx: macroIdx, cellIdx: cellIdx)
                } label: {
                ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                if !piece.isEmpty {
                Image(systemName: piece == "X" ? "xmark" : "circle")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(ApplePieceTheme.color(for: piece))
                }
                }
                .aspectRatio(1, contentMode: .fit)
                }
                .buttonStyle(.plain)
                .disabled(!isActiveTarget || !piece.isEmpty)
                }
                }
                .padding(5)
                }
                }
                .aspectRatio(1, contentMode: .fit)
                }
                }
