#if os(watchOS)
import SwiftUI

// MARK: - Root watch entry point
// Three-tab design: Play | Options | Score
// Swipe left/right to navigate — no Menu API needed.
struct WatchContentView: View {
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var selectedTab = 0
    @State private var showPicker  = false
    @State private var showHowToPlay = false
    @State private var showWhatsNew  = false
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false
    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""

    var body: some View {
        TabView(selection: $selectedTab) {

            // ── Tab 1: Play ──────────────────────────────
            WatchGameView(
                game: game,
                onNewGame: { showPicker = true }
            )
            .tag(0)

            // ── Tab 2: Options ───────────────────────────
            WatchOptionsView(
                game: game,
                difficultyManager: difficultyManager,
                onModeChange: { mode in
                    game.matchMode = mode
                    if mode == .bot {
                        showPicker = true
                    } else {
                        game.humanPiece = "X"
                        startFresh()
                    }
                    selectedTab = 0
                },
                onGameModeChange: { gm in
                    game.activeGameMode = gm
                    startFresh()
                    selectedTab = 0
                }
            )
            .tag(1)

            // ── Tab 3: Score ─────────────────────────────
            WatchScoreView(
                game: game,
                onReset: { game.resetScores() },
                onHowToPlay: { showHowToPlay = true },
                onWhatsNew:  { showWhatsNew  = true }
            )
            .tag(2)
        }
        .tabViewStyle(.page)
        .sheet(isPresented: $showPicker) {
            WatchPiecePickerView(humanPiece: $game.humanPiece) {
                showPicker = false
                startFresh()
            }
        }
        .sheet(isPresented: $showHowToPlay) {
            HowToPlayView(isPresented: $showHowToPlay)
        }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewView(isPresented: $showWhatsNew)
        }
        .onAppear {
            game.matchMode = .bot
            game.botLevel  = difficultyManager.selectedLevel
            difficultyManager.fetchDifficulty()

            if !hasSeenHowToPlay {
                showHowToPlay = true
                hasSeenHowToPlay = true
            } else if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                      lastTrackedVersion != v {
                showWhatsNew      = true
                lastTrackedVersion = v
            }
        }
        .onChange(of: difficultyManager.selectedLevel) { _, newLevel in
            game.botLevel = newLevel
        }
    }

    private func startFresh() {
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame()
    }
}

// MARK: - Tab 1: Game
// Strategy: board fills the full screen width.
// A slim frosted bar overlays the bottom with score + buttons.
// Status (turn/result) sits above the board in the nav title area via .navigationSubtitle.
private struct WatchGameView: View {
    @ObservedObject var game: GameViewModel
    let onNewGame: () -> Void

    var body: some View {
        GeometryReader { geo in
            // Board side = full screen width, capped to screen height minus the overlay bar
            let overlayH: CGFloat = 44
            let boardSide = min(geo.size.width, geo.size.height - overlayH)

            ZStack(alignment: .bottom) {
                // Board centred in available space above the overlay
                WatchBoardView(game: game)
                    .frame(width: boardSide, height: boardSide)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(.bottom, overlayH)

                // Frosted overlay bar at the bottom
                WatchOverlayBar(game: game, onNewGame: onNewGame)
                    .frame(height: overlayH)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(edges: .bottom)
        .containerBackground(.black, for: .tabView)
        .navigationTitle(game.resultMessage ?? game.turnOwnerLabel)
    }
}
private struct WatchOptionsView: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var difficultyManager: BotDifficultyManager
    let onModeChange: (MatchMode) -> Void
    let onGameModeChange: (GameMode) -> Void

    private let tiers: [(Int, String, Color)] = [
        (1, "Rookie",    .green),
        (2, "Cadet",     .teal),
        (3, "Tactician", .blue),
        (4, "Veteran",   .purple),
        (5, "Nemesis",   .red)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {

                // ── Match mode ───────────────────────────
                WatchSectionHeader("PLAYERS")
                HStack(spacing: 8) {
                    WatchChip(
                        label: "Bot",
                        icon: "cpu",
                        isSelected: game.matchMode == .bot
                    ) { onModeChange(.bot) }
                    WatchChip(
                        label: "2P",
                        icon: "person.2",
                        isSelected: game.matchMode == .localPassAndPlay
                    ) { onModeChange(.localPassAndPlay) }
                }

                // ── Difficulty (bot only) ─────────────────
                if game.matchMode == .bot {
                    WatchSectionHeader("DIFFICULTY")
                    ForEach(tiers, id: \.0) { level, name, color in
                        Button {
                            difficultyManager.saveDifficultyToCloud(level: level)
                            game.botLevel = level
                        } label: {
                            HStack {
                                Text(name).foregroundStyle(color)
                                Spacer()
                                if difficultyManager.selectedLevel == level {
                                    Image(systemName: "checkmark")
                                        .font(.caption2.bold())
                                        .foregroundStyle(color)
                                }
                            }
                            .font(.system(.footnote, design: .rounded))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // ── Game mode ────────────────────────────
                WatchSectionHeader("RULES")
                ForEach(GameMode.allCases) { mode in
                    Button {
                        onGameModeChange(mode)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(mode.rawValue)
                                    .font(.system(.footnote, design: .rounded).weight(.medium))
                                Text(mode.description)
                                    .font(.system(size: 9, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                            }
                            Spacer()
                            if game.activeGameMode == mode {
                                Image(systemName: "checkmark")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .containerBackground(.black.gradient, for: .tabView)
        .navigationTitle("Options")
    }
}

// MARK: - Tab 3: Score
private struct WatchScoreView: View {
    @ObservedObject var game: GameViewModel
    let onReset: () -> Void
    let onHowToPlay: () -> Void
    let onWhatsNew: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {

                WatchSectionHeader("SESSION")
                WatchScoreRow(label: "X",     value: game.scoreX,    color: .blue)
                WatchScoreRow(label: "O",     value: game.scoreO,    color: .orange)
                WatchScoreRow(label: "Draws", value: game.drawCount, color: .secondary)

                if game.winStreak > 1 {
                    WatchSectionHeader("STREAK")
                    HStack(spacing: 4) {
                        Text("🔥")
                        Text("\(game.winStreak) in a row")
                            .font(.system(.footnote, design: .rounded))
                    }
                }

                WatchSectionHeader("INFO")
                Button("How to Play", action: onHowToPlay)
                    .font(.system(.footnote, design: .rounded))
                Button("What's New",  action: onWhatsNew)
                    .font(.system(.footnote, design: .rounded))

                WatchSectionHeader("RESET")
                Button(role: .destructive, action: onReset) {
                    Label("Reset Scores", systemImage: "trash")
                        .font(.system(.footnote, design: .rounded))
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .containerBackground(.black.gradient, for: .tabView)
        .navigationTitle("Score")
    }
}

// MARK: - Shared small components
private struct WatchSectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .kerning(1.2)
    }
}

private struct WatchChip: View {
    let label: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(isSelected ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct WatchScoreRow: View {
    let label: String
    let value: Int
    let color: Color
    var body: some View {
        HStack {
            Text(label).foregroundStyle(color)
            Spacer()
            Text("\(value)")
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .font(.system(.footnote, design: .rounded).weight(.medium))
    }
}

// MARK: - Full-screen board
private struct WatchBoardView: View {
    @ObservedObject var game: GameViewModel

    var body: some View {
        GeometryReader { geo in
            let cell = geo.size.width / 3
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: 3),
                spacing: 0
            ) {
                ForEach(0..<9, id: \.self) { index in
                    WatchCell(
                        piece: game.board[index],
                        isWinCell: game.winningLine?.contains(index) ?? false,
                        isDisabled: shouldDisable(index),
                        cellSize: cell,
                        action: { game.humanTapped(index: index) }
                    )
                    .frame(width: cell, height: cell)
                }
            }
        }
    }

    private func shouldDisable(_ index: Int) -> Bool {
        !game.board[index].isEmpty ||
        game.isGameOver ||
        (game.matchMode == .bot && game.currentToken == game.botPiece)
    }
}

private struct WatchCell: View {
    let piece: String
    let isWinCell: Bool
    let isDisabled: Bool
    let cellSize: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // Cell background
                Rectangle()
                    .fill(
                        isWinCell
                            ? (piece == "X" ? Color.blue.opacity(0.4) : Color.orange.opacity(0.4))
                            : Color.white.opacity(0.12)
                    )

                // Grid border lines — right + bottom so they tile
                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: cellSize, height: 1.5)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 1.5, height: cellSize)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                // Piece — font scales to 55% of cell size so it never overflows
                if !piece.isEmpty {
                    Text(piece)
                        .font(.system(size: cellSize * 0.55, weight: .bold, design: .rounded))
                        .foregroundStyle(piece == "X" ? Color.blue : Color.orange)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .animation(.snappy(duration: 0.18), value: piece)
        .animation(.easeInOut(duration: 0.2), value: isWinCell)
    }
}

// MARK: - Bottom overlay bar: scores + undo + new game
private struct WatchOverlayBar: View {
    @ObservedObject var game: GameViewModel
    let onNewGame: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            // X score with active indicator
            HStack(spacing: 3) {
                if !game.isGameOver && game.currentToken == "X" {
                    Circle().fill(Color.blue).frame(width: 5, height: 5)
                }
                Text("\(game.scoreX)")
                    .foregroundStyle(.blue)
            }
            .frame(maxWidth: .infinity)

            // Undo
            Button { game.undoMove() } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .disabled(!game.canUndo)

            // New game
            Button(action: onNewGame) {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)

            // O score with active indicator
            HStack(spacing: 3) {
                Text("\(game.scoreO)")
                    .foregroundStyle(.orange)
                if !game.isGameOver && game.currentToken == "O" {
                    Circle().fill(Color.orange).frame(width: 5, height: 5)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .font(.system(.caption2, design: .rounded).bold())
        .padding(.horizontal, 6)
    }
}

// MARK: - Piece picker sheet (watch-sized)
struct WatchPiecePickerView: View {
    @Binding var humanPiece: String
    let onConfirm: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("Pick a piece")
                .font(.headline)

            HStack(spacing: 12) {
                watchPieceButton("X", color: .blue)
                watchPieceButton("O", color: .orange)
            }

            Button("Start", action: onConfirm)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.top, 4)
    }

    private func watchPieceButton(_ piece: String, color: Color) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                humanPiece = piece
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(humanPiece == piece ? color.opacity(0.2) : Color.secondary.opacity(0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(humanPiece == piece ? color : .clear, lineWidth: 2)
                    )
                Text(piece)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
            }
            .frame(width: 52, height: 52)
        }
        .buttonStyle(.plain)
        .scaleEffect(humanPiece == piece ? 1.06 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: humanPiece)
    }
}

#Preview("Game Board") {
    let game = GameViewModel()
    return WatchGameView(game: game, onNewGame: {})
        .frame(width: 176, height: 215)
}

#Preview("Game Board 40mm") {
    let game = GameViewModel()
    return WatchGameView(game: game, onNewGame: {})
        .frame(width: 162, height: 197)
}

#Preview("Full App") {
    WatchContentView()
}

#endif
