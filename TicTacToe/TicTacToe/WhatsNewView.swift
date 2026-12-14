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
            symbol: "square.grid.3x3.topleft.filled",
            color: ApplePieceTheme.xColor,
            title: "Mega Grid Sizes",
            subtitle: "Play classic 3×3 or expand up to 4×4, 5×5, 8×8, 12×12, and 15×15 Gomoku boards."
        ),
        WhatsNewFeature(
            symbol: "sparkles",
            color: ApplePieceTheme.oColor,
            title: "Liquid Glass Design",
            subtitle: "Sculpted frosted glass tiles, specular highlights, and vibrant Red X and Blue O pieces."
        ),
        WhatsNewFeature(
            symbol: "brain.head.profile",
            color: .purple,
            title: "Smarter Adaptive AI",
            subtitle: "Five kid-friendly levels from Easy to Super Hard, powered by threat-space search on large grids."
        ),
        WhatsNewFeature(
            symbol: "clock.arrow.circlepath",
            color: .orange,
            title: "Move-by-Move Replay",
            subtitle: "Review any finished match step by step to spot winning forks and clever blocks."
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
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(ApplePieceTheme.oGradient)
                    .padding(.bottom, 4)

                Text("What’s New")
                    .font(.largeTitle.weight(.bold))

                Text("Version " + appVersion)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(features) { feature in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: feature.symbol)
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(feature.color)
                                .frame(width: 34, height: 34)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(feature.title)
                                    .font(.headline)

                                Text(feature.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
            }

            Button {
                isPresented = false
            } label: {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(28)
        #if os(macOS)
        .frame(width: 440, height: 500)
        #endif
    }

    private var watchBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("What’s New")
                        .font(.headline)
                    Text("v" + appVersion)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                ForEach(features) { feature in
                    VStack(alignment: .leading, spacing: 3) {
                        Label(feature.title, systemImage: feature.symbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(feature.color)

                        Text(feature.subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                Button("Continue") {
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
            .padding(.horizontal, 6)
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
    }
}

#Preview {
    WhatsNewView(isPresented: .constant(true))
}
