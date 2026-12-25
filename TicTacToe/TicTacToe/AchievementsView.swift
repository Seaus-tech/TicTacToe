// AchievementsView.swift
// TicTacToe
//
// In-app Achievements screen. Calls GKAchievement.loadAchievements to read
// the five registered achievement IDs from Game Center and shows each one's
// progress, completion status, and display name.
//
// The five IDs registered in OnlineGameManager.reportMatchAchievements:
//   com.SeausTech.TicTacToe.firstwin
//   com.SeausTech.TicTacToe.beatmaster
//   com.SeausTech.TicTacToe.megagrid
//   com.SeausTech.TicTacToe.streak5
//   com.SeausTech.TicTacToe.onlinewin

import SwiftUI
import GameKit
import Combine

// ============================================================================
// MARK: - Local achievement metadata (display names & descriptions)
// ============================================================================

struct AchievementMeta {
    let id: String
    let title: String
    let description: String
    let icon: String          // SF Symbol
    let color: Color
}

private let knownAchievements: [AchievementMeta] = [
    AchievementMeta(
        id: "com.SeausTech.TicTacToe.firstwin",
        title: "First Victory",
        description: "Win any match against a bot or online opponent.",
        icon: "star.fill",
        color: .yellow
    ),
    AchievementMeta(
        id: "com.SeausTech.TicTacToe.beatmaster",
        title: "Master Slayer",
        description: "Beat the Super Hard (level 5) bot.",
        icon: "cpu.fill",
        color: .red
    ),
    AchievementMeta(
        id: "com.SeausTech.TicTacToe.megagrid",
        title: "Mega Grid",
        description: "Win a match on a 12×12 or 15×15 board.",
        icon: "square.grid.3x3.topleft.filled",
        color: .purple
    ),
    AchievementMeta(
        id: "com.SeausTech.TicTacToe.streak5",
        title: "On Fire",
        description: "Win 5 matches in a row.",
        icon: "flame.fill",
        color: .orange
    ),
    AchievementMeta(
        id: "com.SeausTech.TicTacToe.onlinewin",
        title: "Online Champion",
        description: "Win a live match via Game Center online play.",
        icon: "antenna.radiowaves.left.and.right",
        color: .blue
    )
]

// ============================================================================
// MARK: - ViewModel
// ============================================================================

@MainActor
final class AchievementsViewModel: ObservableObject {
    @Published var entries: [AchievementEntry] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil

    struct AchievementEntry: Identifiable {
        let id: String
        let meta: AchievementMeta
        let percentComplete: Double
        let isCompleted: Bool
    }

    func load() {
        guard GKLocalPlayer.local.isAuthenticated else {
            // Build the list from local metadata only, all at 0%
            entries = knownAchievements.map {
                AchievementEntry(id: $0.id, meta: $0, percentComplete: 0, isCompleted: false)
            }
            errorMessage = "Sign in to Game Center to sync progress."
            return
        }

        isLoading = true
        errorMessage = nil

        Task {
            do {
                let gcAchievements = try await GKAchievement.loadAchievements()
                let progressMap = Dictionary(
                    uniqueKeysWithValues: gcAchievements.map { ($0.identifier ?? "", $0.percentComplete) }
                )
                entries = knownAchievements.map { meta in
                    let pct = progressMap[meta.id] ?? 0
                    return AchievementEntry(
                        id: meta.id,
                        meta: meta,
                        percentComplete: pct,
                        isCompleted: pct >= 100
                    )
                }
                isLoading = false
            } catch {
                errorMessage = "Could not load achievements: \(error.localizedDescription)"
                // Show local metadata at 0% so the screen isn't empty
                entries = knownAchievements.map {
                    AchievementEntry(id: $0.id, meta: $0, percentComplete: 0, isCompleted: false)
                }
                isLoading = false
            }
        }
    }
}

// ============================================================================
// MARK: - View
// ============================================================================

#if !os(watchOS)
struct AchievementsView: View {
    @StateObject private var vm = AchievementsViewModel()

    private var completedCount: Int { vm.entries.filter(\.isCompleted).count }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ACHIEVEMENTS")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                        Text("\(completedCount) of \(knownAchievements.count) Unlocked")
                            .font(.title2.weight(.bold))
                    }
                    Spacer()
                    if vm.isLoading {
                        ProgressView()
                    } else {
                        Button {
                            vm.load()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(18)
                .liquidGlassStyle(cornerRadius: 22)

                if let error = vm.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(14)
                        .liquidGlassStyle(cornerRadius: 14)
                }

                // Achievement rows
                ForEach(vm.entries) { entry in
                    achievementRow(entry)
                }
            }
            .padding(24)
            .frame(maxWidth: 580)
            .frame(maxWidth: .infinity)
        }
        .onAppear { vm.load() }
    }

    private func achievementRow(_ entry: AchievementsViewModel.AchievementEntry) -> some View {
        HStack(spacing: 14) {
            // Icon circle
            ZStack {
                Circle()
                    .fill(entry.isCompleted
                          ? entry.meta.color.opacity(0.22)
                          : Color.primary.opacity(0.08))
                    .frame(width: 50, height: 50)

                Image(systemName: entry.isCompleted ? entry.meta.icon : "lock.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(entry.isCompleted ? entry.meta.color : .secondary)
            }

            // Text + progress
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(entry.meta.title)
                        .font(.headline.weight(.bold))
                    Spacer()
                    Text(entry.isCompleted ? "✓ Unlocked" : String(Int(entry.percentComplete)) + "%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(entry.isCompleted ? .green : .secondary)
                }

                Text(entry.meta.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                // Progress bar (only show when not complete and > 0%)
                if !entry.isCompleted && entry.percentComplete > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.primary.opacity(0.12))
                            RoundedRectangle(cornerRadius: 3)
                                .fill(entry.meta.color)
                                .frame(width: geo.size.width * (entry.percentComplete / 100))
                        }
                    }
                    .frame(height: 5)
                    .padding(.top, 2)
                }
            }
        }
        .padding(16)
        .liquidGlassStyle(cornerRadius: 20)
        .opacity(entry.isCompleted ? 1.0 : 0.72)
    }
}
#endif // !os(watchOS)
