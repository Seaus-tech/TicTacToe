// MARK: - Modes.swift — compiled on all platforms
#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

enum MatchMode: Hashable {
    case online, bot, localPassAndPlay
}

enum GameMode: String, CaseIterable, Identifiable {
    case classic      = "Classic"
    case quantumFading = "Quantum Fading"
    case inverse      = "Inverse (Misere)"
    case gravityDrop  = "Gravity Drop"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .classic:       return "Classic"
        case .quantumFading: return "Vanishing Pieces"
        case .inverse:       return "Reverse (Don't Make 3!)"
        case .gravityDrop:   return "Drop Down"
        }
    }

    var description: String {
        switch self {
        case .classic:       return "Regular rules! Get 3 in a row to win."
        case .quantumFading: return "Pieces disappear after 3 turns each so the board stays fresh!"
        case .inverse:       return "Try NOT to get 3 in a row — first to make a line loses!"
        case .gravityDrop:   return "Pieces drop to the bottom, just like Connect Four."
        }
    }

    var subtitle: String {
        switch self {
        case .classic:       return "Great for practicing your skills."
        case .quantumFading: return "Old pieces vanish so games never stall."
        case .inverse:       return "Play backwards and trick your opponent!"
        case .gravityDrop:   return "Stack pieces from the bottom up."
        }
    }
}
