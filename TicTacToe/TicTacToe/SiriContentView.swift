import Foundation
import SwiftUI
import AppIntents

#if canImport(FoundationModels) && !os(watchOS) && !os(tvOS)
import FoundationModels
#endif
#if canImport(FoundationModelsCore) && !os(watchOS) && !os(tvOS)
import FoundationModelsCore
#endif

// ============================================================================
// MARK: - 1. Shared Siri Match State
// ============================================================================

enum SiriMatchStorage {
    private static let boardKey = "siri_snippet_board"
    private static let statusKey = "siri_snippet_status"
    private static let gameOverKey = "siri_snippet_gameover"

    static func loadBoard() -> [String] {
        if let saved = UserDefaults.standard.stringArray(forKey: boardKey), saved.count == 9 {
            return saved
        }
        return Array(repeating: "", count: 9)
    }

    static func save(board: [String], status: String, isGameOver: Bool) {
        UserDefaults.standard.set(board, forKey: boardKey)
        UserDefaults.standard.set(status, forKey: statusKey)
        UserDefaults.standard.set(isGameOver, forKey: gameOverKey)
    }

    static func reset() {
        let empty = Array(repeating: "", count: 9)
        save(board: empty, status: "Your turn (X) against Siri (O)", isGameOver: false)
    }

    static func currentStatus() -> String {
        UserDefaults.standard.string(forKey: statusKey) ?? "Your turn (X) against Siri (O)"
    }

    static func isGameOver() -> Bool {
        UserDefaults.standard.bool(forKey: gameOverKey)
    }
}

// ============================================================================
// MARK: - 2. Siri's Brain (Apple Intelligence FoundationModels + SiriBrain Fallback)
// ============================================================================

#if canImport(FoundationModels) && !os(watchOS) && !os(tvOS)
@available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
@Generable
struct AppleAIMoveResponse {
    @Guide(description: "An open board index from 0 to 8 where O should play next.")
    var cellIndex: Int

    @Guide(description: "A short, witty one-sentence Siri-style reaction to the board.")
    var spokenQuip: String
}
#endif

enum SiriBrain {
    struct SiriDecision {
        static var engineStatus: (label: String, isAppleAI: Bool) {
#if canImport(FoundationModels) && !os(watchOS) && !os(tvOS)
            if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *) {
                switch SystemLanguageModel.default.availability {
                case .available:
                    return ("Apple Intelligence Active", true)
                case .unavailable(.deviceNotEligible):
                    return ("SiriBrain (Device Not Eligible)", false)
                case .unavailable(.appleIntelligenceNotEnabled):
                    return ("SiriBrain (Enable Apple Intelligence)", false)
                case .unavailable(.modelNotReady):
                    return ("SiriBrain (Model Downloading…)", false)
                @unknown default:
                    return ("SiriBrain Fallback", false)
                }
            }
            #endif
            return ("SiriBrain Fallback (Pre-OS 26)", false)
        }
        let moveIndex: Int?
        let commentary: String
    }

    static func decideMoveWithAppleAI(board: [String], lastHumanMove: Int) async -> SiriDecision {
        let open = board.indices.filter { board[$0].isEmpty }
        guard !open.isEmpty else {
            return SiriDecision(moveIndex: nil, commentary: "Board’s full—it’s a tie!")
        }

        #if canImport(FoundationModels) && !os(watchOS) && !os(tvOS)
        if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *),
           SystemLanguageModel.default.isAvailable {
            let boardVisual = (0..<3).map { r in
                (0..<3).map { c in
                    let cell = board[r * 3 + c]
                    return cell.isEmpty ? String(r * 3 + c) : cell
                }.joined(separator: " | ")
            }.joined(separator: "\n")

            let prompt = """
            You are Siri playing Tic-Tac-Toe as O against the user (X).
            Available open cell numbers: \(open).
            Current board (numbers show open indices):
            \(boardVisual)
            Pick one valid open index from \(open) to win or block X, and give a short, playful Siri-style comment.
            """

            if let session = try? LanguageModelSession(),
               let reply = try? await session.respond(to: prompt, generating: AppleAIMoveResponse.self),
               open.contains(reply.content.cellIndex) {
                return SiriDecision(
                    moveIndex: reply.content.cellIndex,
                    commentary: reply.content.spokenQuip
                )
            }
        }
        #endif

        return decideMoveFallback(board: board, lastHumanMove: lastHumanMove)
    }

    static func decideMoveFallback(board: [String], lastHumanMove: Int) -> SiriDecision {
        let open = board.indices.filter { board[$0].isEmpty }
        guard !open.isEmpty else {
            return SiriDecision(moveIndex: nil, commentary: "Looks like we’re out of squares!")
        }

        // 1. Immediate win for Siri (O)
        for idx in open {
            var test = board
            test[idx] = "O"
            if hasThree(test, token: "O") {
                return SiriDecision(
                    moveIndex: idx,
                    commentary: "Three in a row for me! Better luck next round."
                )
            }
        }

        // 2. Immediate block against Human (X)
        for idx in open {
            var test = board
            test[idx] = "X"
            if hasThree(test, token: "X") {
                let row = idx / 3 + 1
                let col = idx % 3 + 1
                let quips = [
                    "Nice try! Blocking row \(row), column \(col).",
                    "Not so fast—I’m claiming row \(row), column \(col).",
                    "I saw that two-in-a-row coming! Row \(row), column \(col) is mine."
                ]
                return SiriDecision(
                    moveIndex: idx,
                    commentary: quips.randomElement() ?? quips[0]
                )
            }
        }

        // 3. Center or mirror-symmetry flair
        if board[4].isEmpty {
            return SiriDecision(
                moveIndex: 4,
                commentary: "You left the center open? Don’t mind if I do!"
            )
        }

        let mirrorIndex = 8 - lastHumanMove
        if open.contains(mirrorIndex) && Int.random(in: 1...100) <= 65 {
            let row = mirrorIndex / 3 + 1
            let col = mirrorIndex % 3 + 1
            return SiriDecision(
                moveIndex: mirrorIndex,
                commentary: "I’ll mirror you at row \(row), column \(col). Your move!"
            )
        }

        // 4. Corner preference
        let corners = [ 0, 2, 6, 8 ].filter { open.contains($0) }
        let pick = corners.randomElement() ?? open.randomElement()!
        let row = pick / 3 + 1
        let col = pick % 3 + 1
        return SiriDecision(
            moveIndex: pick,
            commentary: "Hmm... let’s go with row \(row), column \(col). Over to you!"
        )
    }

    static func hasThree(_ b: [String], token: String) -> Bool {
        let lines: [[Int]] = [
            [ 0, 1, 2 ], [ 3, 4, 5 ], [ 6, 7, 8 ],
            [ 0, 3, 6 ], [ 1, 4, 7 ], [ 2, 5, 8 ],
            [ 0, 4, 8 ], [ 2, 4, 6 ]
        ]
        for line in lines {
            if b[line[0]] == token && b[line[1]] == token && b[line[2]] == token {
                return true
            }
        }
        return false
    }
}

// ============================================================================
// MARK: - 3. Siri AppIntents ("Hey Siri, play a round of TicTacToe with me")
// ============================================================================

@available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
struct StartSiriTicTacToeIntent: AppIntent {
    static var title: LocalizedStringResource = "Play a Round of TicTacToe with Siri"
    static var description = IntentDescription("Starts an interactive 3x3 TicTacToe match directly.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        SiriMatchStorage.reset()
        let board = SiriMatchStorage.loadBoard()
        let status = SiriMatchStorage.currentStatus()
        return .result(
            dialog: "Let’s play! You’re X and I’m O—tap any square to make your first move.",
            view: SiriContentView(board: board, statusText: status, isGameOver: false)
        )
    }
}

@available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
struct SiriPlaceMoveIntent: AppIntent {
    static var title: LocalizedStringResource = "Place Move Against Siri"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Cell Index")
    var cellIndex: Int

    init() {
        self.cellIndex = 0
    }

    init(cellIndex: Int) {
        self.cellIndex = cellIndex
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        var board = SiriMatchStorage.loadBoard()

        if SiriMatchStorage.isGameOver() {
            SiriMatchStorage.reset()
            board = SiriMatchStorage.loadBoard()
            return .result(
                dialog: "Fresh board! Your move.",
                view: SiriContentView(board: board, statusText: SiriMatchStorage.currentStatus(), isGameOver: false)
            )
        }

        guard board.indices.contains(cellIndex), board[cellIndex].isEmpty else {
            return .result(
                dialog: "That square is already taken—pick an open one!",
                view: SiriContentView(board: board, statusText: SiriMatchStorage.currentStatus(), isGameOver: false)
            )
        }

        // 1. Human places X
        board[cellIndex] = "X"
        if SiriBrain.hasThree(board, token: "X") {
            let msg = "You beat Siri! Well played."
            SiriMatchStorage.save(board: board, status: msg, isGameOver: true)
            return .result(
                dialog: "Well played! You got three in a row—I’ll need a rematch soon.",
                view: SiriContentView(board: board, statusText: msg, isGameOver: true)
            )
        }
        if !board.contains("") {
            let msg = "It’s a tie between you and Siri!"
            SiriMatchStorage.save(board: board, status: msg, isGameOver: true)
            return .result(
                dialog: "Board’s full—it’s a draw!",
                view: SiriContentView(board: board, statusText: msg, isGameOver: true)
            )
        }

        // 2. Siri replies as O using Apple Intelligence (FoundationModels) or SiriBrain fallback
        let siriTurn = await SiriBrain.decideMoveWithAppleAI(board: board, lastHumanMove: cellIndex)
        let spokenReply = siriTurn.commentary
        if let move = siriTurn.moveIndex {
            board[move] = "O"
            }
            if SiriBrain.hasThree(board, token: "O") {
            let msg = "Siri wins this round!"
            SiriMatchStorage.save(board: board, status: msg, isGameOver: true)
            return .result(
            dialog: IntentDialog(stringLiteral: spokenReply),
            view: SiriContentView(board: board, statusText: msg, isGameOver: true)
            )
            }
            if !board.contains("") {
            let msg = "It’s a tie between you and Siri!"
            SiriMatchStorage.save(board: board, status: msg, isGameOver: true)
            return .result(
            dialog: "Stalemate—nobody gets through!",
            view: SiriContentView(board: board, statusText: msg, isGameOver: true)
            )
            }
            let status = "Your turn (X) vs. Siri (O)"
            SiriMatchStorage.save(board: board, status: status, isGameOver: false)
            return .result(
            dialog: IntentDialog(stringLiteral: spokenReply),
            view: SiriContentView(board: board, statusText: status, isGameOver: false)
            )
            }
            }
            @available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
            struct SiriResetMatchIntent: AppIntent {
            static var title: LocalizedStringResource = "Reset Siri TicTacToe Board"
            static var openAppWhenRun: Bool = false
            @MainActor
            func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
            SiriMatchStorage.reset()
            return .result(
            dialog: "New round ready—you’re X!",
            view: SiriContentView(
            board: SiriMatchStorage.loadBoard(),
            statusText: SiriMatchStorage.currentStatus(),
            isGameOver: false
            )
            )
            }
            }
// ============================================================================
// MARK: - 3b. Deep-Link Launch Requests + Full-App App Intents
//         ("Start a Chaos match", "Start a Gravity Drop game",
//          "Check my win streak"). These queue a launch marker that
//          ContentView consumes on appear to configure the REAL game engine
//          instead of staying inside the snippet-card board above.
// ============================================================================

enum TicTacToeDeepLink {
    static let storageKey = "pendingDeepLinkKind"

    enum Kind: String {
        case chaosMatch
        case gravityDrop
    }

    /// Called from an AppIntent before the app opens.
    static func queue(_ kind: Kind) {
        UserDefaults.standard.set(kind.rawValue, forKey: storageKey)
    }

    /// Called once from the app UI; returns and clears any queued request.
    static func consume() -> Kind? {
        let raw = UserDefaults.standard.string(forKey: storageKey)
        if raw != nil {
            UserDefaults.standard.removeObject(forKey: storageKey)
        }
        return raw.flatMap(Kind.init(rawValue:))
    }
}

@available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
struct StartChaosMatchIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a Chaos Match"
    static var description = IntentDescription("Opens TicTacToe straight into a Chaos power-up match against the bot.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        TicTacToeDeepLink.queue(.chaosMatch)
        return .result(
            dialog: "Chaos Arena unlocked — energy power-ups are live the moment TicTacToe opens."
        )
    }
}

@available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
struct StartGravityDropIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a Gravity Drop Game"
    static var description = IntentDescription("Opens TicTacToe straight into a 4×4 Gravity Drop match.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        TicTacToeDeepLink.queue(.gravityDrop)
        return .result(
            dialog: "Gravity Drop is ready — pieces fall to the floor as soon as TicTacToe opens."
        )
    }
}

@available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
struct CheckStreaksIntent: AppIntent {
    static var title: LocalizedStringResource = "Check My Win Streak"
    static var description = IntentDescription("Reads your current win streak and daily puzzle streak out loud.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let defaults = UserDefaults.standard
        let winStreak = defaults.integer(forKey: "winStreak")
        let dailyPuzzleStreak = defaults.integer(forKey: "dailyPuzzleStreak")

        let winPart: String
        if winStreak == 1 { winPart = "1 win in a row" } else { winPart = "\(winStreak) wins in a row" }
        let puzzlePart: String
        if dailyPuzzleStreak == 1 { puzzlePart = "a 1-day streak" } else { puzzlePart = "a \(dailyPuzzleStreak)-day streak" }
        let streakDialog = "You're on \(winPart), with \(puzzlePart). Keep it up!"
        return .result(dialog: IntentDialog(stringLiteral: streakDialog))
    }
}

            // ============================================================================
            // MARK: - 4. AppShortcutsProvider (Zero-Setup Voice Phrases)
            // ============================================================================
            @available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
            struct TicTacToeSiriShortcuts: AppShortcutsProvider {
            static var appShortcuts: [AppShortcut] {
                AppShortcut(
                    intent: StartSiriTicTacToeIntent(),
                    phrases: [
                        "Play a round of TicTacToe with me in \(.applicationName)",
                        "Play TicTacToe with Siri in \(.applicationName)",
                        "Challenge Siri in \(.applicationName)"
                    ],
                    shortTitle: "Play with Siri",
                    systemImageName: "waveform.circle.fill"
                )
                AppShortcut(
                    intent: StartChaosMatchIntent(),
                    phrases: [
                        "Start a Chaos match in \(.applicationName)",
                        "Play a Chaos match in \(.applicationName)"
                    ],
                    shortTitle: "Start Chaos Match",
                    systemImageName: "bolt.fill"
                )
                AppShortcut(
                    intent: StartGravityDropIntent(),
                    phrases: [
                        "Start a Gravity Drop game in \(.applicationName)",
                        "Play Gravity Drop in \(.applicationName)"
                    ],
                    shortTitle: "Gravity Drop",
                    systemImageName: "arrow.down.circle.fill"
                )
                AppShortcut(
                    intent: CheckStreaksIntent(),
                    phrases: [
                        "Check my win streak in \(.applicationName)",
                        "How many wins in a row do I have in \(.applicationName)"
                    ],
                    shortTitle: "Check Win Streak",
                    systemImageName: "flame.fill"
                )
            }
            }
            // ============================================================================
            // MARK: - 5. SiriContentView (Interactive Snippet Card Rendered Inside Siri)
            // ============================================================================
            @available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *)
            struct SiriContentView: View {
            let board: [String]
            let statusText: String
            let isGameOver: Bool
            private let siriGradient = LinearGradient(
            colors: [.cyan, .purple, .pink],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
            )
            var body: some View {
            VStack(spacing: 12) {
            HStack(spacing: 8) {
            Image(systemName: "waveform.circle.fill")
            .font(.title3)
            .foregroundStyle(siriGradient)
            Text("NEO-GRID • VS. SIRI")
            .font(.caption.weight(.heavy))
            Spacer()
            Text(isGameOver ? "FINAL" : "LIVE")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(siriGradient.opacity(0.22), in: Capsule())
            }
                Text(statusText)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)

                let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(0..<9) { idx in
            let token = board.indices.contains(idx) ? board[idx] : ""
            Button(intent: SiriPlaceMoveIntent(cellIndex: idx)) {
            ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
            )
            if token == "X" {
            Image(systemName: "xmark")
            .font(.system(size: 24, weight: .heavy, design: .rounded))
            .foregroundStyle(ApplePieceTheme.xColor)
            } else if token == "O" {
            Image(systemName: "circle")
            .font(.system(size: 24, weight: .heavy, design: .rounded))
            .foregroundStyle(siriGradient)
            }
            }
            .frame(height: 58)
            }
            .buttonStyle(.plain)
            .disabled(!token.isEmpty || isGameOver)
            }
            }
            .frame(maxWidth: 230)
            Button(intent: SiriResetMatchIntent()) {
            Label(isGameOver ? "Play Siri Again" : "Reset Round", systemImage: "arrow.clockwise")
            .font(.caption.weight(.bold))
            }
            .buttonStyle(.bordered)
            }
            .padding(14)
            }
            }
