// MARK: - Modes.swift — compiled on all platforms
#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

// MARK: - Match mode — which opponent type is active
enum MatchMode: Hashable {
    case online
    case bot
    case localPassAndPlay
}

// MARK: - Game mode — rule variations
enum GameMode: String, CaseIterable, Identifiable {
    case classic      = "Classic"
    case quantumFading = "Quantum Fading"
    case inverse      = "Inverse (Misere)"
    case gravityDrop  = "Gravity Drop"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .classic:       return "Standard rules. Get 3 in a row to win."
        case .quantumFading: return "Pieces fade after 3 turns each — keeps the grid dynamic."
        case .inverse:       return "Avoid 3 in a row! First to complete a line loses."
        case .gravityDrop:   return "Pieces fall to the lowest empty row, like Connect Four."
        }
    }

    var subtitle: String {
        switch self {
        case .classic:       return "Perfect for testing core skills."
        case .quantumFading: return "Endgames never become static loops."
        case .inverse:       return "Forces completely backwards thinking."
        case .gravityDrop:   return "Modifies column physics and board control."
        }
    }
}
