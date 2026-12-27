//
//  WatchOnlineView.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/26/26.
//


import SwiftUI
import GameKit

#if os(watchOS)
struct WatchOnlineView: View {
    @ObservedObject var game: GameViewModel
    @ObservedObject var gameManager: OnlineGameManager
    let skin: PieceSkin
    let palette: NeonPalette
    let onLeaveMatch: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if gameManager.currentMatch != nil {
                if gameManager.showFirstTurnVote {
                    voteCard
                } else {
                    activeMatchCard
                }
            } else if gameManager.isSearchingWatchMatch {
                searchingCard
            } else {
                lobbyCard
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
    }

    // MARK: - Lobby

    private var lobbyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.title3.weight(.bold))
                .foregroundStyle(.blue)

            Text("Cross-Play Arena")
                .font(.headline)

            Text(gameManager.isPlayerAuthenticated
                 ? "Match with iPhone, iPad, Mac, Vision & Watch."
                 : "Game Center offline. Check paired iPhone or Apple ID.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let err = gameManager.watchMatchError {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            Button {
                gameManager.startWatchMatchmaking()
            } label: {
                Label("Find Match", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!gameManager.isPlayerAuthenticated)

            if !gameManager.isPlayerAuthenticated {
                Button("Retry Sign-In") {
                    gameManager.authenticatePlayer()
                }
                .font(.caption2)
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - Searching

    private var searchingCard: some View {
        VStack(spacing: 10) {
            ProgressView()
                .tint(.blue)

            Text("Searching for rival…")
                .font(.caption.weight(.bold))

            Text("Looking across Game Center")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Button(role: .cancel) {
                gameManager.cancelWatchMatchmaking()
            } label: {
                Text("Cancel")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 8)
    }

    // MARK: - First-Turn Coin Vote

    private var voteCard: some View {
        VStack(spacing: 8) {
            Text("vs. \(gameManager.opponentName)")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text("Who goes first?")
                .font(.caption.weight(.heavy))

            if let decision = gameManager.resolvedFirstTurn {
                Text(decision.localIsFirst ? "You go first (X)!" : "\(gameManager.opponentName) goes first!")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.green)
                    .multilineTextAlignment(.center)
            } else {
                ForEach(FirstTurnVote.allCases, id: \.self) { vote in
                    Button {
                        gameManager.submitFirstTurnVote(vote)
                    } label: {
                        HStack {
                            Text(vote.title)
                                .font(.caption2.weight(.bold))
                            Spacer()
                            if gameManager.localVote == vote {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(gameManager.localVote != nil)
                }

                if gameManager.localVote != nil && gameManager.remoteVote == nil {
                    Text("Waiting for rival's vote…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Active Match Controls

    private var activeMatchCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Circle()
                    .fill(.green)
                    .frame(width: 6, height: 6)
                Text("YOU (\(game.humanPiece)) vs \(gameManager.opponentName)")
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            }

            Text(game.resultMessage ?? game.turnOwnerLabel)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(game.currentToken == game.humanPiece ? .primary : .secondary)

            if game.isGameOver {
                Button {
                    game.startNewGame(keepPiece: true)
                    gameManager.requestNewVoteSession()
                } label: {
                    Label("Rematch", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }

            Button(role: .destructive) {
                onLeaveMatch()
            } label: {
                Text("Leave Match")
                    .font(.caption2)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }
}
#endif