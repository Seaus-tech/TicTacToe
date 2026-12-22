import SwiftUI

enum ApplePieceTheme {
    static let xColor = Color(red: 1.0, green: 0.18, blue: 0.33)
    static let oColor = Color(red: 0.0, green: 0.48, blue: 1.0)

    static let xGradient = LinearGradient(
        colors: [
            Color(red: 1.0, green: 0.23, blue: 0.19),
            Color(red: 1.0, green: 0.18, blue: 0.33)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let oGradient = LinearGradient(
        colors: [
            Color(red: 0.20, green: 0.68, blue: 0.90),
            Color(red: 0.0, green: 0.48, blue: 1.0)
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
