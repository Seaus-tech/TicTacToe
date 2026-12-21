import SwiftUI

struct HowToPlayRule: Identifiable {
    let id = UUID()
    let symbol: String
    let color: Color
    let title: String
    let summary: String
}

struct HowToPlayView: View {
    @Binding var isPresented: Bool

    private let basics: [HowToPlayRule] = [
        HowToPlayRule(
            symbol: "xmark.circle.fill",
            color: ApplePieceTheme.xColor,
            title: "Take Turns",
            summary: "Red X always goes first, then Blue O. Tap any open glass tile to place your piece."
        ),
        HowToPlayRule(
            symbol: "square.grid.3x3.topleft.filled",
            color: ApplePieceTheme.oColor,
            title: "Pick Your Grid Size",
            summary: "Win by connecting 3 in a row on 3×3, 4 on 4×4, 5 on 5×5, 8 on 8×8, or 5 in a row on giant 12×12 and 15×15 boards."
        ),
        HowToPlayRule(
            symbol: "brain.head.profile",
            color: .purple,
            title: "Five Bot Levels",
            summary: "Start on Easy to practice, or challenge Medium, Hard, and Super Hard when you are ready."
        )
    ]

    private let modes: [HowToPlayRule] = [
        HowToPlayRule(
            symbol: "star.fill",
            color: .blue,
            title: "Classic",
            summary: "Standard rules—be the first player to line up your pieces across, down, or diagonally."
        ),
        HowToPlayRule(
            symbol: "sparkles",
            color: .cyan,
            title: "Quantum Fading",
            summary: "Pieces fade away after a few turns! Watch the board shift so you never get stuck in a tie."
        ),
        HowToPlayRule(
            symbol: "arrow.triangle.2.circlepath",
            color: .orange,
            title: "Inverse",
            summary: "Reverse rules—if you make a full line of your own pieces, you lose! Force the other player to connect."
        ),
        HowToPlayRule(
            symbol: "arrow.down.to.line",
            color: .green,
            title: "Gravity Drop",
            summary: "Tap any column and your piece drops all the way to the lowest empty spot at the bottom."
        )
    ]

    var body: some View {
        #if os(watchOS)
        watchBody
        #else
        standardBody
        #endif
    }

    private var standardBody: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(ApplePieceTheme.xGradient)
                    .padding(.bottom, 2)

                Text("How to Play")
                    .font(.largeTitle.weight(.bold))

                Text("Quick rules for every grid size and game mode")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sectionHeader("The Basics")

                    ForEach(basics) { item in
                        ruleRow(item)
                    }

                    Divider()
                        .padding(.vertical, 4)

                    sectionHeader("Game Modes")

                    ForEach(modes) { item in
                        ruleRow(item)
                    }
                }
                .padding(.horizontal, 8)
            }

            Button {
                isPresented = false
            } label: {
                Text("Got It")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(28)
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }

    private var watchBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("How to Play")
                    .font(.headline)

                ForEach(basics + modes) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        Label(item.title, systemImage: item.symbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(item.color)

                        Text(item.summary)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                Button("Got It") {
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
            .padding(.horizontal, 6)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.title3.weight(.bold))
    }

    private func ruleRow(_ item: HowToPlayRule) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(item.color)
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.headline)

                Text(item.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    HowToPlayView(isPresented: .constant(true))
}
