#if os(visionOS)
import SwiftUI
import GameKit

// visionOS uses a standard NavigationSplitView but with RealityKit-aware
// materials and ornament-style panels. Glass APIs are unavailable so we
// use .regularMaterial throughout.
struct VisionContentView: View {
    @EnvironmentObject private var gameManager: OnlineGameManager
    @StateObject private var game = GameViewModel()
    @StateObject private var difficultyManager = BotDifficultyManager()

    @State private var activeMode: MatchMode = .bot
    @State private var selectedGameMode: GameMode = .classic
    @State private var showPiecePicker = false
    @State private var showWhatsNew = false
    @State private var showHowToPlay = false
    @AppStorage("appAppearance") private var appearance = 0
    @AppStorage("lastTrackedVersion") private var lastTrackedVersion = ""
    @AppStorage("hasSeenHowToPlay") private var hasSeenHowToPlay = false

    private var preferredScheme: ColorScheme? {
        switch appearance { case 1: .light; case 2: .dark; default: nil }
    }

    var body: some View {
        NavigationSplitView {
            List {
                Label("Play", systemImage: "gamecontroller").tag(0)
                Label("Options", systemImage: "slider.horizontal.3").tag(1)
                Label("Score", systemImage: "chart.bar").tag(2)
            }
            .navigationTitle("NEO-GRID")
        } detail: {
            VisionGameView(
                game: game,
                activeMode: activeMode,
                onNewGame: {
                    if activeMode == .bot { showPiecePicker = true } else { startFreshGame() }
                }
            )
        }
        .sheet(isPresented: $showPiecePicker) {
            PiecePickerSheet(humanPiece: $game.humanPiece) {
                showPiecePicker = false
                startFreshGame()
            }
            .preferredColorScheme(preferredScheme)
        }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewView(isPresented: $showWhatsNew)
                .preferredColorScheme(preferredScheme)
        }
        .sheet(isPresented: $showHowToPlay) {
            HowToPlayView(isPresented: $showHowToPlay)
                .preferredColorScheme(preferredScheme)
        }
        .alert("Opponent Disconnected", isPresented: $game.opponentDisconnected) {
            Button("OK") { endOnlineMatch() }
        } message: {
            Text("Your opponent left the game.")
        }
        .onAppear(perform: setupGame)
        .onChange(of: selectedGameMode) { _, m in game.activeGameMode = m; startFreshGame() }
        .onChange(of: activeMode) { _, m in
            game.matchMode = m
            if m == .bot { showPiecePicker = true }
            else { game.humanPiece = "X"; startFreshGame() }
        }
    }

    private func setupGame() {
        game.onlineManager = gameManager
        game.matchMode = activeMode
        game.activeGameMode = selectedGameMode
        game.botLevel = difficultyManager.selectedLevel
        difficultyManager.fetchDifficulty()
        if !hasSeenHowToPlay { showHowToPlay = true }
        else if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                lastTrackedVersion != v { showWhatsNew = true; lastTrackedVersion = v }
    }

    private func startFreshGame() {
        game.matchMode = activeMode
        game.botLevel = difficultyManager.selectedLevel
        game.startNewGame()
    }

    private func endOnlineMatch() {
        gameManager.currentMatch?.disconnect()
        gameManager.currentMatch = nil
        activeMode = .bot; game.matchMode = .bot; game.startNewGame()
    }
}

private struct VisionGameView: View {
    @ObservedObject var game: GameViewModel
    let activeMode: MatchMode
    let onNewGame: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            // Score bar
            HStack(spacing: 32) {
                visionScore("X", value: game.scoreX, color: .blue)
                visionScore("Draws", value: game.drawCount, color: .secondary)
                visionScore("O", value: game.scoreO, color: .orange)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

            // Turn / result
            HStack(spacing: 8) {
                if !game.isGameOver {
                    Circle()
                        .fill(game.currentToken == "X" ? Color.blue : Color.orange)
                        .frame(width: 10, height: 10)
                }
                Text(game.resultMessage ?? game.turnOwnerLabel)
                    .font(.headline)
                    .foregroundStyle(game.isGameOver ? .primary : .secondary)
            }
            .animation(.default, value: game.resultMessage)

            // Board
            VisionBoardView(game: game, activeMode: activeMode)
                .frame(maxWidth: 500, maxHeight: 500)

            // Actions
            HStack(spacing: 16) {
                Button {
                    game.undoMove()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
                .disabled(!game.canUndo)

                Button("New Game", action: onNewGame)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func visionScore(_ title: String, value: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text(value, format: .number).font(.title2.weight(.semibold))
                .contentTransition(.numericText())
        }
        .frame(minWidth: 60)
    }
}

private struct VisionBoardView: View {
    @ObservedObject var game: GameViewModel
    let activeMode: MatchMode

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
                spacing: 2
            ) {
                ForEach(0..<9, id: \.self) { index in
                    VisionCell(
                        piece: game.board[index],
                        isWinCell: game.winningLine?.contains(index) ?? false,
                        isDisabled: !game.board[index].isEmpty || game.isGameOver ||
                            (activeMode == .bot && game.currentToken == game.botPiece) ||
                            (activeMode == .online && game.currentToken != game.humanPiece),
                        action: { game.humanTapped(index: index) }
                    )
                    .aspectRatio(1, contentMode: .fit)
                }
            }
            .background(.separator)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct VisionCell: View {
    let piece: String
    let isWinCell: Bool
    let isDisabled: Bool
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                (isWinCell
                    ? (piece == "X" ? Color.blue.opacity(0.2) : Color.orange.opacity(0.2))
                    : Color.primary.opacity(hovered ? 0.1 : 0.04)
                )
                .overlay(
                    isWinCell ? RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(piece == "X" ? Color.blue : Color.orange, lineWidth: 3) : nil
                )

                if !piece.isEmpty {
                    Text(piece)
                        .font(.system(size: 56, weight: .medium, design: .rounded))
                        .foregroundStyle(piece == "X" ? .blue : .orange)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovered = $0 }
        .animation(.snappy, value: piece)
        .animation(.easeInOut(duration: 0.25), value: isWinCell)
    }
}
#endif
