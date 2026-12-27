import SwiftUI
import WidgetKit

// ============================================================================
// MARK: - 1. Daily Tactical Puzzle ("Mate in 1 / Fork in 2")
// ============================================================================

struct DailyPuzzle: Identifiable, Codable {
    let id: Int
    let title: String
    let objective: String
    let board: [String]
    let winningMoves: [Int]
    let explanation: String
}

/// Shared puzzle catalogue + day resolution used by the iOS/iPadOS/macOS/tvOS/visionOS
/// Daily Puzzle screen and the compact watchOS Daily Puzzle tab.
enum DailyPuzzleLibrary {
    static let puzzles: [DailyPuzzle] = [
        DailyPuzzle(
            id: 0,
            title: "The Corner Triangle Fork",
            objective: "X to move — Create an unstoppable two-way threat in 1 move.",
            board: ["X", "O", "", "", "X", "O", "", "", ""],
            winningMoves: [ 6 ],
            explanation: "Row 3, Col 1 threatens both Column 1 and the diagonal at the same time!"
        ),
        DailyPuzzle(
            id: 1,
            title: "Center-Edge Squeeze",
            objective: "X to move — Claim the key square that sets up two winning lines.",
            board: ["X", "", "O", "", "", "", "O", "", "X"],
            winningMoves: [ 4 ],
            explanation: "Row 2, Col 2 completes the main diagonal immediately!"
        ),
        DailyPuzzle(
            id: 2,
            title: "Double-Row Trap",
            objective: "X to move — Place X so O cannot block both threats.",
            board: ["", "X", "O", "X", "X", "O", "O", "", ""],
            winningMoves: [ 7 ],
            explanation: "Row 3, Col 2 threatens Column 2 and forces O into a losing block."
        ),
        DailyPuzzle(
            id: 3,
            title: "Diagonal Counter-Strike",
            objective: "X to move — Block O’s threat while creating your own.",
            board: ["O", "O", "", "", "X", "", "X", "", ""],
            winningMoves: [ 2 ],
            explanation: "Row 1, Col 3 blocks O’s top row AND wins the diagonal in one move!"
        )
    ]

    static var todayKey: String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(comps.year ?? 2026) + "-" + String(comps.month ?? 12) + "-" + String(comps.day ?? 17)
    }

    static var todaysPuzzle: DailyPuzzle {
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        return puzzles[dayOfYear % puzzles.count]
    }
}

// ============================================================================
// MARK: - 1b. Puzzle solver, custom puzzle library & community sync
// ============================================================================

enum PuzzleSolver {
    /// Every open square where placing X immediately completes a 3-in-a-row.
    static func immediateWinningMoves(for board: [String]) -> [Int] {
        let lines: [[Int]] = [
            [ 0, 1, 2 ], [ 3, 4, 5 ], [ 6, 7, 8 ],
            [ 0, 3, 6 ], [ 1, 4, 7 ], [ 2, 5, 8 ],
            [ 0, 4, 8 ], [ 2, 4, 6 ]
        ]
        var moves: [Int] = []
        for index in board.indices where board[index].isEmpty {
            var probe = board
            probe[index] = "X"
            for line in lines {
                let tokens = line.map { probe[$0] }
                if tokens.allSatisfy({ $0 == "X" }) {
                    moves.append(index)
                    break
                }
            }
        }
        return moves
    }
}

enum CustomPuzzleStore {
    private static let key = "neogrid.customPuzzles"

    static func load() -> [DailyPuzzle] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let puzzles = try? JSONDecoder().decode([DailyPuzzle].self, from: data) else {
            return []
        }
        return puzzles
    }

    static func save(_ puzzles: [DailyPuzzle]) {
        guard let data = try? JSONEncoder().encode(puzzles) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func add(_ puzzle: DailyPuzzle) {
        var all = load()
        all.append(puzzle)
        save(all)
    }

    static func remove(id: Int) {
        save(load().filter { $0.id != id })
    }

    static func nextID() -> Int {
        (load().map { $0.id }.max() ?? 100) + 1
    }
}

#if !os(watchOS)
enum CommunityPuzzleSync {
    private static let key = "neogrid.communityPuzzle"

    static func post(_ puzzle: DailyPuzzle) {
        guard let data = try? JSONEncoder().encode(puzzle) else { return }
        let store = NSUbiquitousKeyValueStore.default
        store.set(String(data: data, encoding: .utf8) ?? "", forKey: key)
        store.synchronize()
    }

    static func fetch() -> DailyPuzzle? {
        let store = NSUbiquitousKeyValueStore.default
        guard let raw = store.string(forKey: key),
              let data = raw.data(using: .utf8),
              let puzzle = try? JSONDecoder().decode(DailyPuzzle.self, from: data) else {
            return nil
        }
        return puzzle
    }
}
#endif // !os(watchOS)

struct DailyPuzzleView: View {
    @AppStorage("dailyPuzzleStreak") private var dailyStreak: Int = 0
    @AppStorage("lastSolvedDayKey") private var lastSolvedDayKey: String = ""

    @State private var board: [String] = Array(repeating: "", count: 9)
    @State private var isSolved: Bool = false
    @State private var feedbackMessage: String? = nil

    private var todayKey: String {
        DailyPuzzleLibrary.todayKey
    }

    private var todaysPuzzle: DailyPuzzle {
        DailyPuzzleLibrary.todaysPuzzle
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(.orange)
                    Text("DAILY TACTICAL PUZZLE")
                        .font(.caption.weight(.heavy))
                    Spacer()
                    Label(String(dailyStreak) + "d Streak", systemImage: "flame.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.orange)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassStyle(cornerRadius: 999)
                .frame(maxWidth: 420)

                VStack(spacing: 6) {
                    Text(todaysPuzzle.title)
                        .font(.title2.weight(.bold))
                    Text(todaysPuzzle.objective)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 420)

                let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(0..<9, id: \.self) { idx in
                        let token = board.indices.contains(idx) ? board[idx] : ""
                        Button {
                            handleTap(idx)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(
                                                (isSolved && todaysPuzzle.winningMoves.contains(idx)) ? Color.green : Color.primary.opacity(0.14),
                                                lineWidth: (isSolved && todaysPuzzle.winningMoves.contains(idx)) ? 2.5 : 1
                                            )
                                    )

                                if !token.isEmpty {
                                    Image(systemName: token == "X" ? "xmark" : "circle")
                                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                                        .foregroundStyle(ApplePieceTheme.gradient(for: token))
                                }
                            }
                            .frame(width: 84, height: 84)
                            .liquidGlassStyle(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                        .disabled(!token.isEmpty || isSolved)
                    }
                }
                .frame(width: 272)

                if let feedbackMessage {
                    HStack(spacing: 8) {
                        Image(systemName: isSolved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(isSolved ? .green : .orange)
                        Text(feedbackMessage)
                            .font(.caption.weight(.semibold))
                    }
                    .padding(14)
                    .liquidGlassStyle(cornerRadius: 14)
                    .frame(maxWidth: 420)
                }

                Button {
                    loadPuzzle()
                } label: {
                    Label("Reset Puzzle", systemImage: "arrow.clockwise")
                }
                .liquidGlassButtonStyle(isProminent: false)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear(perform: loadPuzzle)
    }

    private func loadPuzzle() {
        board = todaysPuzzle.board
        isSolved = false
        feedbackMessage = nil
    }

    private func handleTap(_ idx: Int) {
        board[idx] = "X"
        if todaysPuzzle.winningMoves.contains(idx) {
            isSolved = true
            feedbackMessage = "Solved! " + todaysPuzzle.explanation
            SoundAndHaptics.shared.playWinFanfare()
            if lastSolvedDayKey != todayKey {
                lastSolvedDayKey = todayKey
                dailyStreak += 1
                // Mirror to shared App Group so the DailyPuzzleWidget reads
                // the current values without waiting for a 15-minute refresh.
                if let shared = UserDefaults(suiteName: "group.com.SeausTech.TicTacToe") {
                    shared.set(dailyStreak, forKey: "dailyPuzzleStreak")
                    shared.set(lastSolvedDayKey, forKey: "lastSolvedDayKey")
                }
                WidgetCenter.shared.reloadTimelines(ofKind: "DailyPuzzleWidget")
            }
        } else {
            feedbackMessage = "Not quite — O escapes! Tap Reset Puzzle to try again."
            SoundAndHaptics.shared.playDrawTone()
        }
    }
}

// ============================================================================
// MARK: - 2. Grid Masters Boss Campaign Ladder
// ============================================================================

struct GridBoss: Identifiable {
    let id: Int
    let name: String
    let title: String
    let icon: String
    let color: Color
    let boardSize: BoardSize
    let gameMode: GameMode
    let botLevel: Int
    let description: String
}

struct BossCampaignView: View {
    @AppStorage("defeatedBossIDs") private var defeatedRaw: String = ""
    let onChallengeBoss: (GridBoss) -> Void

    private let bosses: [GridBoss] = [
        GridBoss(id: 1, name: "Vector-01", title: "Academy Sentry", icon: "shield.fill", color: .cyan, boardSize: .three, gameMode: .classic, botLevel: 1, description: "Classic 3×3 warm-up match."),
        GridBoss(id: 2, name: "Prism-X", title: "Gravity Warden", icon: "arrow.down.circle.fill", color: .blue, boardSize: .four, gameMode: .gravityDrop, botLevel: 2, description: "4×4 Gravity Drop — pieces fall to the floor."),
        GridBoss(id: 3, name: "Mirage", title: "Quantum Phantom", icon: "sparkles", color: .purple, boardSize: .three, gameMode: .quantumFading, botLevel: 3, description: "3×3 Quantum Fading — old pieces vanish."),
        GridBoss(id: 4, name: "Paradox", title: "Reverse Architect", icon: "arrow.uturn.backward.circle.fill", color: .orange, boardSize: .four, gameMode: .inverse, botLevel: 3, description: "4×4 Inverse — making 4 in a row loses!"),
        GridBoss(id: 5, name: "Titan-8", title: "Sector Commander", icon: "square.grid.3x3.topleft.filled", color: .pink, boardSize: .eight, gameMode: .classic, botLevel: 4, description: "8×8 Full-Line tactical endurance battle."),
        GridBoss(id: 6, name: "APEX-OMEGA", title: "Gomoku Grandmaster", icon: "crown.fill", color: .yellow, boardSize: .fifteen, gameMode: .classic, botLevel: 5, description: "15×15 5-in-a-row final championship.")
    ]

    private var defeatedSet: Set<Int> {
        Set(defeatedRaw.split(separator: ",").compactMap { Int($0) })
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("GRID MASTERS CAMPAIGN")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                        Text(String(defeatedSet.count) + " of " + String(bosses.count) + " Bosses Defeated")
                            .font(.title2.weight(.bold))
                    }
                    Spacer()
                    Image(systemName: "crown.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.yellow)
                    }
                    .padding(18)
                    .liquidGlassStyle(cornerRadius: 22)
                    ForEach(bosses) { boss in
                    let isDefeated = defeatedSet.contains(boss.id)
                    HStack(spacing: 14) {
                    ZStack {
                    Circle()
                    .fill(boss.color.opacity(0.18))
                    .frame(width: 50, height: 50)
                    Image(systemName: isDefeated ? "checkmark.seal.fill" : boss.icon)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(isDefeated ? .green : boss.color)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                    Text(boss.name + " • " + boss.title)
                    .font(.headline.weight(.bold))
                    Text(boss.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(isDefeated ? "Rematch" : "Battle") {
                    onChallengeBoss(boss)
                    }
                    .liquidGlassButtonStyle(isProminent: !isDefeated)
                    }
                    .padding(16)
                    .liquidGlassStyle(cornerRadius: 20)
                    }
                    }
                    .padding(24)
                    .frame(maxWidth: 580)
                    .frame(maxWidth: .infinity)
                    }
                    }
                    }
                    // ============================================================================
                    // MARK: - 3. Pass-and-Play Knockout Tournament Bracket
                    // ============================================================================
                    struct TournamentBracketView: View {
                    @State private var playerNames: [String] = ["Player 1", "Player 2", "Player 3", "Player 4"]
                    @State private var semi1Winner: String? = nil
                    @State private var semi2Winner: String? = nil
                    @State private var champion: String? = nil
                    var body: some View {
                    ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                    VStack(spacing: 4) {
                    Text("4-PLAYER KNOCKOUT TOURNAMENT")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                    Text(champion == nil ? "Living Room Championship" : "Champion: " + (champion ?? ""))
                    .font(.title2.weight(.bold))
                    }
                    // Player Name Inputs
                    VStack(alignment: .leading, spacing: 10) {
                    Text("CONTENDERS")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                    ForEach(0..<4) { idx in
                    TextField("Contender " + String(idx + 1), text: $playerNames[idx])
                    #if os(iOS) || os(macOS) || os(visionOS)
                        .textFieldStyle(.roundedBorder)
                        #endif
                    }
                    }
                    .padding(16)
                    .liquidGlassStyle(cornerRadius: 20)
                    // Semifinal 1
                    matchupCard(
                    title: "SEMIFINAL 1",
                    p1: playerNames[0],
                    p2: playerNames[1],
                    winner: semi1Winner,
                    onSelectWinner: { semi1Winner = $0; champion = nil }
                    )
                    // Semifinal 2
                    matchupCard(
                    title: "SEMIFINAL 2",
                    p1: playerNames[2],
                    p2: playerNames[3],
                    winner: semi2Winner,
                    onSelectWinner: { semi2Winner = $0; champion = nil }
                    )
                    // Grand Final
                    if let f1 = semi1Winner, let f2 = semi2Winner {
                    matchupCard(
                    title: "GRAND FINAL",
                    p1: f1,
                    p2: f2,
                    winner: champion,
                    onSelectWinner: {
                    champion = $0
                    SoundAndHaptics.shared.playWinFanfare()
                    }
                    )
                    }
                    Button("Reset Bracket") {
                    semi1Winner = nil
                    semi2Winner = nil
                    champion = nil
                    }
                    .liquidGlassButtonStyle(isProminent: false)
                    }
                    .padding(24)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                    }
                    }
                    private func matchupCard(
                    title: String,
                    p1: String,
                    p2: String,
                    winner: String?,
                    onSelectWinner: @escaping (String) -> Void
                    ) -> some View {
                    VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                    Button {
                    onSelectWinner(p1)
                    } label: {
                    HStack {
                    Text(p1.isEmpty ? "Player A" : p1)
                    .fontWeight(.semibold)
                    Spacer()
                    if winner == p1 {
                    Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                    }
                    }
                    .padding(10)
                    .background(winner == p1 ? Color.green.opacity(0.20) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Text("VS")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                    Button {
                    onSelectWinner(p2)
                    } label: {
                    HStack {
                    Text(p2.isEmpty ? "Player B" : p2)
                    .fontWeight(.semibold)
                    Spacer()
                    if winner == p2 {
                    Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                    }
                    }
                    .padding(10)
                    .background(winner == p2 ? Color.green.opacity(0.20) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    }
                    }
                    .padding(16)
                    .liquidGlassStyle(cornerRadius: 20)
                    }
                    }

// ============================================================================
// MARK: - 4. Puzzle Editor (author a 3×3 position and save it locally)
// ============================================================================

#if !os(watchOS)
struct PuzzleEditorView: View {
    @State private var board: [String] = Array(repeating: "", count: 9)
    @State private var title: String = ""
    @State private var objective: String = ""
    @State private var explanation: String = ""
    @State private var activePen: String = "X"   // "X", "O", or "erase"
    @State private var savedAlert: Bool = false
    @State private var postedAlert: Bool = false
    @State private var validationError: String? = nil

    private var detectedWinningMoves: [Int] {
        PuzzleSolver.immediateWinningMoves(for: board)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                // Header
                HStack(spacing: 8) {
                    Image(systemName: "pencil.and.ruler.fill")
                        .foregroundStyle(.purple)
                    Text("PUZZLE EDITOR")
                        .font(.caption.weight(.heavy))
                    Spacer()
                    Text(detectedWinningMoves.isEmpty ? "No win detected" : "\(detectedWinningMoves.count) win move(s)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(detectedWinningMoves.isEmpty ? Color.secondary : Color.green)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassStyle(cornerRadius: 999)
                .frame(maxWidth: 420)

                // Pen selector
                HStack(spacing: 10) {
                    ForEach(["X", "O", "erase"], id: \.self) { pen in
                        Button { activePen = pen } label: {
                            Label(pen == "erase" ? "Erase" : pen,
                                  systemImage: pen == "X" ? "xmark" : pen == "O" ? "circle" : "eraser")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(activePen == pen ? Color.purple.opacity(0.25) : Color.primary.opacity(0.08),
                                            in: Capsule())
                                .overlay(Capsule().strokeBorder(activePen == pen ? Color.purple : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 3×3 edit grid
                let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(0..<9) { idx in
                        let token = board[idx]
                        let isWin = detectedWinningMoves.contains(idx)
                        Button {
                            if activePen == "erase" {
                                board[idx] = ""
                            } else {
                                board[idx] = (board[idx] == activePen) ? "" : activePen
                            }
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(isWin ? Color.green.opacity(0.18) : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(isWin ? Color.green : Color.primary.opacity(0.14),
                                                          lineWidth: isWin ? 2 : 1)
                                    )
                                if !token.isEmpty {
                                    Image(systemName: token == "X" ? "xmark" : "circle")
                                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                                        .foregroundStyle(ApplePieceTheme.gradient(for: token))
                                }
                            }
                            .frame(width: 84, height: 84)
                            .liquidGlassStyle(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 272)

                // Metadata fields
                VStack(spacing: 12) {
                    #if os(iOS) || os(macOS) || os(visionOS)
                    TextField("Puzzle title", text: $title)
                        .textFieldStyle(.roundedBorder)
                    TextField("Objective (shown to solver)", text: $objective)
                        .textFieldStyle(.roundedBorder)
                    TextField("Explanation (shown after solve)", text: $explanation)
                        .textFieldStyle(.roundedBorder)
                    #endif
                }
                .frame(maxWidth: 272)

                if let error = validationError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                // Actions
                HStack(spacing: 12) {
                    Button {
                        savePuzzle()
                    } label: {
                        Label("Save Locally", systemImage: "square.and.arrow.down")
                    }
                    .liquidGlassButtonStyle(isProminent: true)

                    Button {
                        postCommunity()
                    } label: {
                        Label("Post to Community", systemImage: "icloud.and.arrow.up")
                    }
                    .liquidGlassButtonStyle(isProminent: false)
                    .disabled(detectedWinningMoves.isEmpty || title.isEmpty)
                }

                Button("Clear Board", role: .destructive) {
                    board = Array(repeating: "", count: 9)
                    validationError = nil
                }
                .liquidGlassButtonStyle(isProminent: false)
            }
            .padding(24)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .alert("Puzzle Saved!", isPresented: $savedAlert) { Button("OK") {} }
        .alert("Posted to Community!", isPresented: $postedAlert) {
            Button("OK") {}
        } message: {
            Text("Your puzzle is now shared via iCloud KV and will appear for other players this month.")
        }
    }

    private func validate() -> Bool {
        if title.trimmingCharacters(in: .whitespaces).isEmpty {
            validationError = "Please add a title."
            return false
        }
        if detectedWinningMoves.isEmpty {
            validationError = "The board must have at least one immediate X winning move."
            return false
        }
        validationError = nil
        return true
    }

    private func savePuzzle() {
        guard validate() else { return }
        let puzzle = DailyPuzzle(
            id: CustomPuzzleStore.nextID(),
            title: title,
            objective: objective.isEmpty ? "X to move — find the winning move." : objective,
            board: board,
            winningMoves: detectedWinningMoves,
            explanation: explanation.isEmpty ? "Well spotted!" : explanation
        )
        CustomPuzzleStore.add(puzzle)
        savedAlert = true
    }

    private func postCommunity() {
        guard validate() else { return }
        let puzzle = DailyPuzzle(
            id: CustomPuzzleStore.nextID(),
            title: title,
            objective: objective.isEmpty ? "X to move — find the winning move." : objective,
            board: board,
            winningMoves: detectedWinningMoves,
            explanation: explanation.isEmpty ? "Well spotted!" : explanation
        )
        CommunityPuzzleSync.post(puzzle)
        CustomPuzzleStore.add(puzzle)
        postedAlert = true
    }
}

// ============================================================================
// MARK: - 5. Community Puzzle View (fetch the monthly iCloud KV puzzle)
// ============================================================================

struct CommunityPuzzleView: View {
    @State private var communityPuzzle: DailyPuzzle? = nil
    @State private var customPuzzles: [DailyPuzzle] = []
    @State private var board: [String] = Array(repeating: "", count: 9)
    @State private var isSolved: Bool = false
    @State private var feedbackMessage: String? = nil
    @State private var selectedPuzzle: DailyPuzzle? = nil
    @State private var isLoading: Bool = true

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                // Community (iCloud KV) puzzle
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "icloud.fill")
                            .foregroundStyle(.blue)
                        Text("MONTHLY COMMUNITY PUZZLE")
                            .font(.caption.weight(.heavy))
                        Spacer()
                        if isLoading {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Button("Refresh") { loadCommunity() }
                                .font(.caption.weight(.bold))
                                .buttonStyle(.borderless)
                        }
                    }

                    if let puzzle = communityPuzzle {
                        puzzleCard(puzzle, isSelected: selectedPuzzle?.id == puzzle.id)
                    } else if !isLoading {
                        Text("No community puzzle this month yet. Post one from the Puzzle Editor!")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .liquidGlassStyle(cornerRadius: 22)
                .frame(maxWidth: 500)

                // Locally saved puzzles
                if !customPuzzles.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("YOUR SAVED PUZZLES")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        ForEach(customPuzzles) { puzzle in
                            puzzleCard(puzzle, isSelected: selectedPuzzle?.id == puzzle.id)
                        }
                    }
                    .frame(maxWidth: 500)
                }

                // Active puzzle board
                if let puzzle = selectedPuzzle {
                    activePuzzleBoard(puzzle)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            loadCommunity()
            customPuzzles = CustomPuzzleStore.load()
        }
    }

    private func puzzleCard(_ puzzle: DailyPuzzle, isSelected: Bool) -> some View {
        Button {
            selectedPuzzle = puzzle
            board = puzzle.board
            isSolved = false
            feedbackMessage = nil
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(puzzle.title)
                        .font(.subheadline.weight(.bold))
                    Text(puzzle.objective)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(isSelected ? .green : .secondary)
                    .font(.caption.weight(.bold))
            }
            .padding(14)
            .background(isSelected ? Color.green.opacity(0.12) : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func activePuzzleBoard(_ puzzle: DailyPuzzle) -> some View {
        VStack(spacing: 12) {
            Text(puzzle.title)
                .font(.title3.weight(.bold))
            Text(puzzle.objective)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(0..<9) { idx in
                    let token = board.indices.contains(idx) ? board[idx] : ""
                    Button { handleTap(idx, puzzle: puzzle) } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.clear)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(
                                            (isSolved && puzzle.winningMoves.contains(idx)) ? Color.green : Color.primary.opacity(0.14),
                                            lineWidth: (isSolved && puzzle.winningMoves.contains(idx)) ? 2.5 : 1
                                        )
                                )
                            if !token.isEmpty {
                                Image(systemName: token == "X" ? "xmark" : "circle")
                                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                                    .foregroundStyle(ApplePieceTheme.gradient(for: token))
                            }
                        }
                        .frame(width: 84, height: 84)
                        .liquidGlassStyle(cornerRadius: 16)
                    }
                    .buttonStyle(.plain)
                    .disabled(!token.isEmpty || isSolved)
                }
            }
            .frame(width: 272)

            if let msg = feedbackMessage {
                HStack(spacing: 8) {
                    Image(systemName: isSolved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(isSolved ? .green : .orange)
                    Text(msg).font(.caption.weight(.semibold))
                }
                .padding(14)
                .liquidGlassStyle(cornerRadius: 14)
            }

            Button { board = puzzle.board; isSolved = false; feedbackMessage = nil } label: {
                Label("Reset", systemImage: "arrow.clockwise")
            }
            .liquidGlassButtonStyle(isProminent: false)
        }
        .padding(20)
        .liquidGlassStyle(cornerRadius: 22)
        .frame(maxWidth: 500)
    }

    private func handleTap(_ idx: Int, puzzle: DailyPuzzle) {
        board[idx] = "X"
        if puzzle.winningMoves.contains(idx) {
            isSolved = true
            feedbackMessage = "Solved! " + puzzle.explanation
            SoundAndHaptics.shared.playWinFanfare()
        } else {
            feedbackMessage = "Not quite — that doesn't create an immediate win. Reset and try again."
            SoundAndHaptics.shared.playDrawTone()
        }
    }

    private func loadCommunity() {
        isLoading = true
        Task {
            // NSUbiquitousKeyValueStore is synchronous but can block momentarily;
            // dispatch off main to avoid any jank on first load.
            let puzzle = await MainActor.run { CommunityPuzzleSync.fetch() }
            communityPuzzle = puzzle
            isLoading = false
        }
    }
}
#endif // !os(watchOS)
