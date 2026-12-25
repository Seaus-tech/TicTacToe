// RatingAndRematch.swift
// TicTacToe
//
// Feature 5: Local Glicko-lite rating per ruleset + rematch queue + Game Center
// leaderboard submission (com.SeausTech.TicTacToe.rating).
//
// Design decisions:
//  • Ratings are stored locally per (BoardSize × GameMode) combination in
//    UserDefaults (key: "glicko_<sizeRaw>_<modeRaw>") so they survive reinstall
//    gracefully (start fresh) but persist across sessions on the same device.
//  • Full Glicko-2 is overkill for local play; we implement the simplified
//    Glicko-1 update equations which are single-match and stateless.
//  • The rematch queue is a simple @Published flag on GameViewModel — when the
//    game ends the UI shows a "Rematch" button that resets the board keeping
//    the same configuration, then increments a counter used by this module.
//  • The highest rating across all rulesets is submitted to Game Center so the
//    global leaderboard rewards depth-of-play.

import Foundation
import SwiftUI
import GameKit
import Combine

// ============================================================================
// MARK: - Glicko-1 engine
// ============================================================================

struct GlickoRating: Codable, Equatable {
    var r: Double      // Rating (default 1500)
    var rd: Double     // Rating Deviation (default 350 → confident after ~10 games)

    static let initial = GlickoRating(r: 1500, rd: 350)

    /// q constant used in Glicko-1
    private static let q = log(10.0) / 400.0

    /// g(RD) function
    private static func g(_ rd: Double) -> Double {
        1.0 / sqrt(1.0 + 3.0 * q * q * rd * rd / (Double.pi * Double.pi))
    }

    /// Expected score E
    private static func expected(r: Double, opponentR: Double, opponentRD: Double) -> Double {
        1.0 / (1.0 + pow(10.0, -g(opponentRD) * (r - opponentR) / 400.0))
    }

    /// Returns a new rating after one result against a virtual opponent.
    /// score: 1.0 = win, 0.5 = draw, 0.0 = loss
    /// opponentR / opponentRD: virtual opponent (defaults to 1500/50 for bot).
    func updated(score: Double, opponentR: Double = 1500, opponentRD: Double = 50) -> GlickoRating {
        let gRD = GlickoRating.g(opponentRD)
        let E = GlickoRating.expected(r: r, opponentR: opponentR, opponentRD: opponentRD)
        let dSquaredInv = GlickoRating.q * GlickoRating.q * gRD * gRD * E * (1 - E)
        let dSquared = dSquaredInv > 0 ? 1.0 / dSquaredInv : 1e9

        let newR = r + (GlickoRating.q / (1.0 / (rd * rd) + 1.0 / dSquared))
            * gRD * (score - E)

        // RD shrinks toward √(1/(1/rd²+1/d²)), floor at 30 so it never collapses
        let newRD = max(30, sqrt(1.0 / (1.0 / (rd * rd) + 1.0 / dSquared)))

        return GlickoRating(r: newR.clamped(to: 100...4000), rd: newRD)
    }
}

extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        Swift.max(range.lowerBound, Swift.min(range.upperBound, self))
    }
}

// ============================================================================
// MARK: - Per-ruleset rating store
// ============================================================================

/// Manages one Glicko rating per (BoardSize × GameMode) combination,
/// persisted to the shared App Group UserDefaults so widgets could read it.
final class RatingStore: ObservableObject {
    @Published private(set) var ratings: [String: GlickoRating] = [:]

    private let defaults: UserDefaults
    private let keyPrefix = "glicko_"

    init() {
        defaults = UserDefaults(suiteName: "group.com.SeausTech.TicTacToe") ?? .standard
        loadAll()
    }

    // MARK: - Public API

    func rating(for size: BoardSize, mode: GameMode) -> GlickoRating {
        ratings[key(size, mode)] ?? .initial
    }

    func record(result: GlickoResult, size: BoardSize, mode: GameMode) {
        let current = rating(for: size, mode: mode)
        let score: Double
        switch result {
        case .win:  score = 1.0
        case .draw: score = 0.5
        case .loss: score = 0.0
        }
        let updated = current.updated(score: score)
        ratings[key(size, mode)] = updated
        save(updated, key: key(size, mode))
    }

    var highestRating: GlickoRating {
        ratings.values.max(by: { $0.r < $1.r }) ?? .initial
    }

    var allRulesets: [(size: BoardSize, mode: GameMode, rating: GlickoRating)] {
        BoardSize.allCases.flatMap { size in
            GameMode.allCases.map { mode in
                (size: size, mode: mode, rating: rating(for: size, mode: mode))
            }
        }
        .filter { $0.rating != .initial }  // only show rulesets that have been played
        .sorted { $0.rating.r > $1.rating.r }
    }

    // MARK: - Private

    private func key(_ size: BoardSize, _ mode: GameMode) -> String {
        keyPrefix + "\(size.dimension)_\(mode.rawValue)"
    }

    private func save(_ rating: GlickoRating, key: String) {
        if let data = try? JSONEncoder().encode(rating) {
            defaults.set(data, forKey: key)
        }
    }

    private func loadAll() {
        // Discover all stored rating keys by iterating known combinations
        for size in BoardSize.allCases {
            for mode in GameMode.allCases {
                let k = key(size, mode)
                if let data = defaults.data(forKey: k),
                   let rating = try? JSONDecoder().decode(GlickoRating.self, from: data) {
                    ratings[k] = rating
                }
            }
        }
    }
}

enum GlickoResult {
    case win, draw, loss
}

// ============================================================================
// MARK: - Rematch queue
// ============================================================================

/// Thin observable wrapper; GameViewModel holds one instance.
/// When `isPending` is true, the UI shows a "Rematch" button.
/// Calling `accept()` increments `matchCount` (used for display) and clears the flag.
@MainActor
final class RematchQueue: ObservableObject {
    @Published var isPending: Bool = false
    @Published var matchCount: Int = 0

    func offer() {
        isPending = true
    }

    func accept() {
        isPending = false
        matchCount += 1
    }

    func decline() {
        isPending = false
    }
}

// ============================================================================
// MARK: - RatingView (shown on the Score tab)
// ============================================================================

struct RatingView: View {
    @ObservedObject var store: RatingStore
    let isGameCenterAvailable: Bool
    let onShowRatingLeaderboard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOCAL GLICKO RATING")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.secondary)
                    Text(String(Int(store.highestRating.r.rounded())))
                        .font(.system(size: 42, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("Peak across all rulesets  ±\(Int(store.highestRating.rd.rounded()))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 36))
                    .foregroundStyle(.blue)
            }
            .padding(18)
            .liquidGlassStyle(cornerRadius: 22)

            if !store.allRulesets.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("BY RULESET")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    ForEach(store.allRulesets, id: \.mode.id) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.size.title + " · " + item.mode.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                Text("±\(Int(item.rating.rd.rounded())) RD")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(Int(item.rating.r.rounded())))
                                .font(.system(.title3, design: .rounded).weight(.heavy))
                                .monospacedDigit()
                                .foregroundStyle(item.rating.r >= 1500 ? .green : .orange)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .liquidGlassStyle(cornerRadius: 16)
                    }
                }
            }

            Button(action: onShowRatingLeaderboard) {
                HStack {
                    Image(systemName: "globe").foregroundStyle(.blue)
                    Text("Global Rating Leaderboard").fontWeight(.semibold)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(12)
                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!isGameCenterAvailable)
            .liquidGlassStyle(cornerRadius: 16)

            if !isGameCenterAvailable {
                Text("Sign in to Game Center to compare ratings globally.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
