//
//  FirstTurnVote.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/16/26.
//


import Foundation
import Security
import SwiftUI
import Combine

enum FirstTurnVote: String, Codable, Equatable, CaseIterable {
    case selfFirst
    case opponentFirst

    var title: String {
        switch self {
        case .selfFirst:
            return "I Go First (X)"
        case .opponentFirst:
            return "Rival Goes First (X)"
        }
    }
}

struct FirstTurnDecision: Equatable {
    let localIsFirst: Bool
    let wasTieBreakCoinFlip: Bool
}

enum RandomFirstPlay {
    /// Generates a true hardware-backed cryptographic random UInt64 using Apple's SecRandomCopyBytes.
    static func hardwareRandomUInt64() -> UInt64 {
        var value: UInt64 = 0
        let status = withUnsafeMutableBytes(of: &value) { buffer in
            guard let base = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, MemoryLayout<UInt64>.size, base)
        }
        if status == errSecSuccess {
            return value
        }
        var fallback = SystemRandomNumberGenerator()
        return fallback.next()
    }

    /// Resolves who plays first (X).
    /// - If both players agree on who goes first, honors their choice immediately.
    /// - If both vote for themselves (or both vote for opponent), resolves fairly using combined hardware randomness.
    static func resolve(
        localVote: FirstTurnVote,
        remoteVote: FirstTurnVote,
        localRandom: UInt64,
        remoteRandom: UInt64,
        localPlayerID: String,
        remotePlayerID: String
    ) -> FirstTurnDecision {
        if localVote == .selfFirst && remoteVote == .opponentFirst {
            return FirstTurnDecision(localIsFirst: true, wasTieBreakCoinFlip: false)
        }
        if localVote == .opponentFirst && remoteVote == .selfFirst {
            return FirstTurnDecision(localIsFirst: false, wasTieBreakCoinFlip: false)
        }

        // Both voted themselves (or both voted opponent): true hardware-random tie-break.
        // Combining both devices' SecRandomCopyBytes values ensures both devices compute the exact same fair outcome.
        let combined = localRandom ^ remoteRandom
        if combined != 0 {
            let lowestBitIsOne = (combined & 1) == 1
            let localIsLexSmaller = localPlayerID < remotePlayerID
            let localWins = lowestBitIsOne ? localIsLexSmaller : !localIsLexSmaller
            return FirstTurnDecision(localIsFirst: localWins, wasTieBreakCoinFlip: true)
        }

        return FirstTurnDecision(localIsFirst: localPlayerID < remotePlayerID, wasTieBreakCoinFlip: true)
    }
}

struct FirstTurnVoteSheet: View {
    let opponentName: String
    let localVote: FirstTurnVote?
    let remoteVote: FirstTurnVote?
    let resolvedDecision: FirstTurnDecision?
    let onVote: (FirstTurnVote) -> Void

    @State private var flipDegrees: Double = 0

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(Color.clear)
                    .frame(width: 84, height: 84)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [ApplePieceTheme.xColor, ApplePieceTheme.oColor],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2.5
                            )
                    )
                    .liquidGlassStyle(cornerRadius: 42)

                if let resolvedDecision {
                    Image(systemName: resolvedDecision.localIsFirst ? "xmark" : "circle")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(resolvedDecision.localIsFirst ? ApplePieceTheme.xColor : ApplePieceTheme.oColor)
                } else {
                    Image(systemName: "die.face.5.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.primary)
                }
            }
            .rotation3DEffect(.degrees(flipDegrees), axis: (x: 0, y: 1, z: 0))

            VStack(spacing: 6) {
                Text(headerTitle)
                    .font(.title2.weight(.bold))

                Text(subtitleText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if resolvedDecision == nil {
                VStack(spacing: 12) {
                    Button {
                        onVote(.selfFirst)
                    } label: {
                        HStack {
                            Image(systemName: "xmark")
                                .fontWeight(.heavy)
                                .foregroundStyle(ApplePieceTheme.xColor)
                            Text("I Go First (X)")
                                .fontWeight(.semibold)
                            Spacer()
                            if localVote == .selfFirst {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .liquidGlassStyle(cornerRadius: 14)
                    }
                    .buttonStyle(.plain)
                    .disabled(localVote != nil)

                    Button {
                        onVote(.opponentFirst)
                    } label: {
                        HStack {
                            Image(systemName: "circle")
                                .fontWeight(.heavy)
                                .foregroundStyle(ApplePieceTheme.oColor)
                            Text(opponentName + " Goes First (O)")
                                .fontWeight(.semibold)
                            Spacer()
                            if localVote == .opponentFirst {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .liquidGlassStyle(cornerRadius: 14)
                    }
                    .buttonStyle(.plain)
                    .disabled(localVote != nil)
                }
                .frame(maxWidth: 340)
            }
        }
        .padding(28)
        .frame(minWidth: 340, minHeight: 320)
        .interactiveDismissDisabled(resolvedDecision == nil)
        .onChange(of: resolvedDecision) { _, decision in
            guard let decision else { return }
            if decision.wasTieBreakCoinFlip {
                withAnimation(AppAnimations.coinFlipSpring) {
                    flipDegrees += 720
                }
            } else {
                withAnimation(AppAnimations.coinRevealSpring) {
                    flipDegrees += 360
                }
            }
        }
    }

    private var headerTitle: String {
        if let decision = resolvedDecision {
            return decision.localIsFirst ? "You Go First (X)!" : opponentName + " Goes First (X)!"
        }
        return "Who Goes First?"
    }

    private var subtitleText: String {
        if let decision = resolvedDecision {
            if decision.wasTieBreakCoinFlip {
                return "Both players voted the same — hardware random coin flip decided!"
            }
            return "Both players agreed on starting order."
        }
        if localVote != nil && remoteVote == nil {
            return "Waiting for " + opponentName + " to vote…"
        }
        if localVote == nil && remoteVote != nil {
            return opponentName + " has voted! Pick your choice."
        }
        return "Vote who starts as X. If both pick the same, a true random coin flip decides."
    }
}
