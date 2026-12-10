import SwiftUI

enum ApplePieceTheme {
    static let xColor = Color(red: 0.0, green: 0.48, blue: 1.0)
    static let oColor = Color(red: 1.0, green: 0.18, blue: 0.33)

    static let xGradient = LinearGradient(
        colors: [
            Color(red: 0.20, green: 0.68, blue: 0.90),
            Color(red: 0.0, green: 0.48, blue: 1.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let oGradient = LinearGradient(
        colors: [
            Color(red: 1.0, green: 0.23, blue: 0.19),
            Color(red: 1.0, green: 0.18, blue: 0.33)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func color(for token: String) -> Color {
        token == "X" ? xColor : oColor
    }

    static func gradient(for token: String) -> LinearGradient {
        token == "X" ? xGradient : oGradient
    }
}

extension View {
    @ViewBuilder
    func appleBoardGlass<S: InsettableShape>(
        enabled: Bool = true,
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        #if os(visionOS)
        if enabled {
            if let tint {
                self.glassBackgroundEffect(in: shape)
                    .overlay(shape.fill(tint.opacity(0.18)))
            } else {
                self.glassBackgroundEffect(in: shape)
            }
        } else {
            self.background(.regularMaterial, in: shape)
        }
        #else
        if #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, *), enabled {
            if let tint, interactive {
                self.glassEffect(.regular.tint(tint.opacity(0.22)).interactive(), in: shape)
            } else if let tint {
                self.glassEffect(.regular.tint(tint.opacity(0.22)), in: shape)
            } else if interactive {
                self.glassEffect(.regular.interactive(), in: shape)
            } else {
                self.glassEffect(.regular, in: shape)
            }
        } else {
            self.background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
        }
        #endif
    }
}
