import SwiftUI

struct WhatsNewFeature: Identifiable {
    let id = UUID()
    let symbol: String
    let color: Color
    let title: String
    let subtitle: String
}

struct WhatsNewView: View {
    @Binding var isPresented: Bool

    private let features: [WhatsNewFeature] = [
        WhatsNewFeature(
            symbol: "person.2.wave.2.fill",
            color: ApplePieceTheme.oColor,
            title: "Instant Game Center Invites & Coin Flip",
            subtitle: "Jump straight into live matches from invites, see your rival’s gamertag, and vote on who goes first with a hardware-random coin flip."
        ),
        WhatsNewFeature(
            symbol: "trophy.fill",
            color: .yellow,
            title: "Game Center Achievements",
            subtitle: "Unlock achievements for your first win, beating Super Hard AI, conquering 15×15 boards, and hitting 5-game win streaks."
        ),
        WhatsNewFeature(
            symbol: "square.grid.3x3.square",
            color: ApplePieceTheme.xColor,
            title: "Ultimate 9×9 & Chaos Modifiers",
            subtitle: "Conquer the 9×9 Meta-Grid, unleash Shield, Swap, and 2×2 Bomb power-ups, scout through Fog of War, or race the Blitz Clock."
        ),
        WhatsNewFeature(
            symbol: "crown.fill",
            color: .orange,
            title: "Daily Puzzles, Boss Ladder & Tournaments",
            subtitle: "Solve daily tactical puzzles, defeat 6 themed Grid Masters, or host a 4-player living-room knockout bracket."
        ),
        WhatsNewFeature(
            symbol: "graduationcap.fill",
            color: .green,
            title: "5-Lesson Tutorial & Tie Predictor",
            subtitle: "Master center control and triangle forks in the interactive tutorial, plus get live move hints and inevitable-tie alerts."
        ),
        WhatsNewFeature(
            symbol: "paintbrush.fill",
            color: .purple,
            title: "Piece Skins, Neon Palettes & Sound",
            subtitle: "Customize X and O with Flame & Ice or Sun & Moon skins, switch neon themes, and feel synthesized audio and haptics."
        )
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        Text("What’s New in NEO-GRID")
                            .font(.title.weight(.heavy))
                            .multilineTextAlignment(.center)

                        Text("Version 1.1 brings new arenas, Game Center upgrades, and tactical tools.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(features) { feature in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: feature.symbol)
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(feature.color)
                                    .frame(width: 34, height: 34)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(feature.title)
                                        .font(.headline.weight(.bold))
                                    Text(feature.subtitle)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(20)
                    .liquidGlassStyle(cornerRadius: 22)

                    Button {
                        isPresented = false
                    } label: {
                        Text("Continue to NEO-GRID")
                            .fontWeight(.semibold)
                            .frame(maxWidth: 260)
                    }
                    .liquidGlassButtonStyle(isProminent: true)
                    .controlSize(.large)
                }
                .padding(24)
                .frame(maxWidth: 520)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        isPresented = false
                    }
                }
            }
        }
        .frame(minWidth: 440, minHeight: 540)
    }
}
