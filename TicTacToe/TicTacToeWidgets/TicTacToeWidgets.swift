// TicTacToeWidgets.swift
// TicTacToe
//
// Three Lock Screen / Home Screen widgets that read shared App Group
// UserDefaults so values stay in sync whether updated from the app or
// from a Siri intent:
//
//   WinStreakWidget          — current consecutive-win count
//   DailyPuzzleWidget        — today's solve status + streak
//   BossCampaignWidget       — defeated / total boss count
//
// App Group ID:  group.com.SeausTech.TicTacToe
// UserDefaults keys (must match GameViewModel.swift / CampaignAndPuzzles.swift):
//   "winStreak"              Int
//   "dailyPuzzleStreak"      Int
//   "lastSolvedDayKey"       String  ("YYYY-M-D" or "")
//   "defeatedBossIDs"        String  (comma-separated Int IDs, or "")

import WidgetKit
import SwiftUI

// ============================================================================
// MARK: - Shared App Group store
// ============================================================================

private let appGroupID = "group.com.SeausTech.TicTacToe"
private let totalBossCount = 6

/// Reads all widget-relevant values from the shared App Group UserDefaults.
/// Falls back to `UserDefaults.standard` gracefully so Xcode Previews work.
private struct WidgetStore {
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: appGroupID) ?? .standard
    }

    var winStreak: Int {
        defaults.integer(forKey: "winStreak")
    }

    var dailyPuzzleStreak: Int {
        defaults.integer(forKey: "dailyPuzzleStreak")
    }

    /// True when the puzzle has already been solved today.
    var isTodaySolved: Bool {
        let last = defaults.string(forKey: "lastSolvedDayKey") ?? ""
        return last == todayKey
    }

    var defeatedCount: Int {
        let raw = defaults.string(forKey: "defeatedBossIDs") ?? ""
        return raw.split(separator: ",").compactMap { Int($0) }.count
    }

    // "YYYY-M-D" matching DailyPuzzleLibrary.todayKey
    private var todayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 2026)-\(c.month ?? 1)-\(c.day ?? 1)"
    }
}

// ============================================================================
// MARK: - 1. Win Streak Widget
// ============================================================================

struct WinStreakEntry: TimelineEntry {
    let date: Date
    let streak: Int
}

struct WinStreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> WinStreakEntry {
        WinStreakEntry(date: .now, streak: 3)
    }

    func getSnapshot(in context: Context, completion: @escaping (WinStreakEntry) -> Void) {
        completion(WinStreakEntry(date: .now, streak: WidgetStore().winStreak))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WinStreakEntry>) -> Void) {
        let entry = WinStreakEntry(date: .now, streak: WidgetStore().winStreak)
        // Refresh when the app writes a new value — WidgetCenter.shared.reloadAll()
        // is called from GameViewModel. The policy here is a generous fallback
        // of 15 minutes so the widget is never stale for more than a session.
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct WinStreakWidgetView: View {
    let entry: WinStreakEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ZStack {
            // Gradient background that echoes the neon Crimson & Cobalt palette
            LinearGradient(
                colors: [
                    Color(red: 1.0, green: 0.22, blue: 0.37).opacity(0.85),
                    Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.85)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: family == .systemSmall ? 4 : 8) {
                Image(systemName: "flame.fill")
                    .font(family == .systemSmall ? .title2 : .largeTitle)
                    .foregroundStyle(.white)

                Text(entry.streak, format: .number)
                    .font(family == .systemSmall
                          ? .system(size: 36, weight: .heavy, design: .rounded)
                          : .system(size: 56, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text(entry.streak == 1 ? "Win in a Row" : "Wins in a Row")
                    .font(family == .systemSmall ? .caption2 : .caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }
            .padding(family == .systemSmall ? 10 : 16)
        }
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [
                    Color(red: 1.0, green: 0.22, blue: 0.37),
                    Color(red: 0.04, green: 0.52, blue: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

struct WinStreakWidget: Widget {
    let kind = "WinStreakWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WinStreakProvider()) { entry in
            WinStreakWidgetView(entry: entry)
        }
        .configurationDisplayName("Win Streak")
        .description("Your current consecutive-win count in NEO-GRID.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

// ============================================================================
// MARK: - 2. Daily Puzzle Widget
// ============================================================================

struct DailyPuzzleEntry: TimelineEntry {
    let date: Date
    let streak: Int
    let isSolvedToday: Bool
}

struct DailyPuzzleProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyPuzzleEntry {
        DailyPuzzleEntry(date: .now, streak: 7, isSolvedToday: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyPuzzleEntry) -> Void) {
        let store = WidgetStore()
        completion(DailyPuzzleEntry(date: .now, streak: store.dailyPuzzleStreak, isSolvedToday: store.isTodaySolved))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyPuzzleEntry>) -> Void) {
        let store = WidgetStore()
        let entry = DailyPuzzleEntry(date: .now, streak: store.dailyPuzzleStreak, isSolvedToday: store.isTodaySolved)

        // Refresh at midnight so "Solved today" flips to "Unsolved" for the new day.
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        comps.day! += 1
        comps.hour = 0
        comps.minute = 1
        let midnight = Calendar.current.date(from: comps) ?? Calendar.current.date(byAdding: .hour, value: 1, to: .now)!
        completion(Timeline(entries: [entry], policy: .after(midnight)))
    }
}

struct DailyPuzzleWidgetView: View {
    let entry: DailyPuzzleEntry
    @Environment(\.widgetFamily) private var family

    private var statusText: String { entry.isSolvedToday ? "Solved Today ✓" : "Unsolved Today" }
    private var statusColor: Color { entry.isSolvedToday ? .green : .orange }

    var body: some View {
        VStack(spacing: family == .systemSmall ? 4 : 8) {
            Image(systemName: "calendar.badge.clock")
                .font(family == .systemSmall ? .title2 : .largeTitle)
                .foregroundStyle(.orange)

            #if os(iOS)
        let showTitle = (family != .accessoryCircular)
        #else
        let showTitle = true
        #endif
        if showTitle {
                Text(statusText)
                    .font(family == .systemSmall ? .caption2 : .subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(statusColor)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.orange)
                Text(entry.streak, format: .number)
                    .font(family == .systemSmall
                          ? .system(size: 22, weight: .heavy, design: .rounded)
                          : .system(size: 32, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
            }

            if family == .systemMedium || family == .systemLarge {
                Text(entry.streak == 1 ? "Day Streak" : "Day Streak")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(family == .systemSmall ? 8 : 14)
        .containerBackground(.regularMaterial, for: .widget)
    }
}

struct DailyPuzzleWidget: Widget {
    let kind = "DailyPuzzleWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyPuzzleProvider()) { entry in
            DailyPuzzleWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Puzzle")
        .description("Today's solve status and your daily puzzle streak.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

// ============================================================================
// MARK: - 3. Boss Campaign Widget
// ============================================================================

struct BossCampaignEntry: TimelineEntry {
    let date: Date
    let defeatedCount: Int
    let totalCount: Int
}

struct BossCampaignProvider: TimelineProvider {
    func placeholder(in context: Context) -> BossCampaignEntry {
        BossCampaignEntry(date: .now, defeatedCount: 3, totalCount: totalBossCount)
    }

    func getSnapshot(in context: Context, completion: @escaping (BossCampaignEntry) -> Void) {
        completion(BossCampaignEntry(date: .now, defeatedCount: WidgetStore().defeatedCount, totalCount: totalBossCount))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BossCampaignEntry>) -> Void) {
        let entry = BossCampaignEntry(date: .now, defeatedCount: WidgetStore().defeatedCount, totalCount: totalBossCount)
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct BossCampaignWidgetView: View {
    let entry: BossCampaignEntry
    @Environment(\.widgetFamily) private var family

    private var fraction: Double {
        entry.totalCount > 0 ? Double(entry.defeatedCount) / Double(entry.totalCount) : 0
    }
    private var isComplete: Bool { entry.defeatedCount >= entry.totalCount }

    var body: some View {
        VStack(spacing: family == .systemSmall ? 4 : 8) {
            Image(systemName: isComplete ? "crown.fill" : "crown")
                .font(family == .systemSmall ? .title2 : .largeTitle)
                .foregroundStyle(.yellow)

            Text("\(entry.defeatedCount)/\(entry.totalCount)")
                .font(family == .systemSmall
                      ? .system(size: 28, weight: .heavy, design: .rounded)
                      : .system(size: 42, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .contentTransition(.numericText())

            #if os(iOS)
        let showTitle = (family != .accessoryCircular)
        #else
        let showTitle = true
        #endif
        if showTitle {
                // Progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(.primary.opacity(0.12))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isComplete ? Color.yellow : Color(red: 0.04, green: 0.52, blue: 1.0))
                            .frame(width: max(0, geo.size.width * fraction))
                    }
                }
                .frame(height: 6)

                Text(isComplete ? "All Bosses Defeated!" : "Bosses Defeated")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(family == .systemSmall ? 8 : 14)
        .containerBackground(.regularMaterial, for: .widget)
    }
}

struct BossCampaignWidget: Widget {
    let kind = "BossCampaignWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BossCampaignProvider()) { entry in
            BossCampaignWidgetView(entry: entry)
        }
        .configurationDisplayName("Boss Campaign")
        .description("Your Grid Masters boss campaign progress.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

// ============================================================================
// MARK: - Widget Bundle (entry point for the Extension target)
// ============================================================================

struct TicTacToeWidgetBundle: WidgetBundle {
    var body: some Widget {
        WinStreakWidget()
        DailyPuzzleWidget()
        BossCampaignWidget()
    }
}

// ============================================================================
// MARK: - Previews
// ============================================================================

#Preview("Win Streak — small", as: .systemSmall) {
    WinStreakWidget()
} timeline: {
    WinStreakEntry(date: .now, streak: 7)
    WinStreakEntry(date: .now, streak: 0)
}

#Preview("Daily Puzzle — small", as: .systemSmall) {
    DailyPuzzleWidget()
} timeline: {
    DailyPuzzleEntry(date: .now, streak: 14, isSolvedToday: true)
    DailyPuzzleEntry(date: .now, streak: 14, isSolvedToday: false)
}

#Preview("Boss Campaign — medium", as: .systemMedium) {
    BossCampaignWidget()
} timeline: {
    BossCampaignEntry(date: .now, defeatedCount: 4, totalCount: 6)
    BossCampaignEntry(date: .now, defeatedCount: 6, totalCount: 6)
}
