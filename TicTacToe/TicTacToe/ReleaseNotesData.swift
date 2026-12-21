#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

struct FeatureItem: Identifiable {
    let id = UUID()
    let emoji: String
    let tintColor: Color
    let text: String
}

struct FeatureGroup: Identifiable {
    let id = UUID()
    let sectionTitle: String
    let items: [FeatureItem]
}

struct ReleaseNotesRegistry {
    // Keep this version in lockstep with WhatsNewView.swift and the App Store
    // Connect "What's New" text for the matching release.
    static let currentVersion = "1.1"

    // Each item is one bullet in the What's New screen. The v1.1 list mirrors
    // WhatsNewView.swift feature-for-feature.
    static let latestNotes: [FeatureGroup] = [
        FeatureGroup(
            sectionTitle: "MULTIPLAYER & GAME CENTER",
            items: [
                FeatureItem(emoji: "👥", tintColor: ApplePieceTheme.oColor,
                            text: "Instant Game Center invites: jump straight into live matches, see your rival’s gamertag, and sync board setup automatically."),
                FeatureItem(emoji: "🪙", tintColor: .yellow,
                            text: "New first-turn vote sheet with a hardware-random 3D coin flip decides fairly who plays X."),
                FeatureItem(emoji: "🏆", tintColor: .yellow,
                            text: "Game Center achievements for your first win, beating Super Hard AI, conquering giant grids, 5-win streaks, and online victories.")
            ]
        ),
        FeatureGroup(
            sectionTitle: "NEW ARENAS & TACTICAL MODES",
            items: [
                FeatureItem(emoji: "9️⃣", tintColor: ApplePieceTheme.xColor,
                            text: "Ultimate 9×9 Meta-Grid mode: win mini-boards to conquer the full grid."),
                FeatureItem(emoji: "⚡", tintColor: .orange,
                            text: "Chaos Power-Ups: charge energy and unleash Shield, Swap, and 2×2 Bomb — including a power-up savvy bot."),
                FeatureItem(emoji: "🌫️", tintColor: .cyan,
                            text: "Fog of War hides distant cells until you scout near them, and the 10-second Blitz Clock punishes slow turns."),
                FeatureItem(emoji: "🧩", tintColor: .purple,
                            text: "Daily tactical puzzles with a streak counter, a 6-boss Grid Masters campaign ladder, and 4-player knockout tournaments.")
            ]
        ),
        FeatureGroup(
            sectionTitle: "STUDIO & COACHING",
            items: [
                FeatureItem(emoji: "🎓", tintColor: .green,
                            text: "5-lesson interactive tutorial with guided move hints, plus a tie predictor that flags inevitable draws in bot, local, and online matches."),
                FeatureItem(emoji: "🎨", tintColor: .purple,
                            text: "5 piece skins, 4 neon palettes, synthesized sound effects, haptics, and the Laser Victory Beam."),
                FeatureItem(emoji: "⌚", tintColor: .blue,
                            text: "Apple Watch, Apple TV, and Vision Pro join the studio with scrolling watch tabs and full feature parity on the big screen and in spatial computing.")
            ]
        )
    ]
}
