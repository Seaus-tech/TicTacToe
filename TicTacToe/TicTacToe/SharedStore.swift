import Foundation

/// Single place where app-side gameplay milestones are mirrored so the main
/// app, Siri App Intents, and the WidgetKit extension all read the same facts
/// (Win Streak, Daily Puzzle streak, Boss Campaign progress, Launch presets).
///
/// Values are written to both the standard defaults (single-app fallback) and,
/// when the App Group is entitled, the shared `group.com.SeausTech.TicTacToe`
/// suite that the widget target reads.
enum SharedStore {
    static let appGroupID = "group.com.SeausTech.TicTacToe"

    static var groupDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    private static func set(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: key)
        groupDefaults?.set(value, forKey: key)
    }

    private static func get(_ key: String) -> Any? {
        groupDefaults?.object(forKey: key) ?? UserDefaults.standard.object(forKey: key)
    }

    // MARK: - Win Streak

    static var winStreak: Int {
        get { (get("sharedWinStreak") as? Int) ?? 0 }
        set { set("sharedWinStreak", newValue) }
    }

    // MARK: - Daily Puzzle

    static var dailyPuzzleStreak: Int {
        get { (get("sharedDailyStreak") as? Int) ?? 0 }
        set { set("sharedDailyStreak", newValue) }
    }

    static var dailyPuzzleSolvedKey: String {
        get { (get("sharedDailySolvedKey") as? String) ?? "" }
        set { set("sharedDailySolvedKey", newValue) }
    }

    // MARK: - Boss Campaign

    static var defeatedBossCount: Int {
        get { (get("sharedDefeatedBossCount") as? Int) ?? 0 }
        set { set("sharedDefeatedBossCount", newValue) }
    }

    // MARK: - Launch presets (written by Siri App Intents, consumed once)

    static var launchPresetChaos: Bool {
        get { UserDefaults.standard.bool(forKey: "launchPresetChaos") }
        set { UserDefaults.standard.set(newValue, forKey: "launchPresetChaos") }
    }

    static var launchPresetOpenScore: Bool {
        get { UserDefaults.standard.bool(forKey: "launchPresetOpenScore") }
        set { UserDefaults.standard.set(newValue, forKey: "launchPresetOpenScore") }
    }

    static var launchPresetOpenDaily: Bool {
        get { UserDefaults.standard.bool(forKey: "launchPresetOpenDaily") }
        set { UserDefaults.standard.set(newValue, forKey: "launchPresetOpenDaily") }
    }

    static func consumeLaunchPreset() -> (chaos: Bool, openScore: Bool, openDaily: Bool)? {
        let chaos = launchPresetChaos
        let openScore = launchPresetOpenScore
        let openDaily = launchPresetOpenDaily
        guard chaos || openScore || openDaily else { return nil }

        UserDefaults.standard.removeObject(forKey: "launchPresetChaos")
        UserDefaults.standard.removeObject(forKey: "launchPresetOpenScore")
        UserDefaults.standard.removeObject(forKey: "launchPresetOpenDaily")
        return (chaos, openScore, openDaily)
    }
}
