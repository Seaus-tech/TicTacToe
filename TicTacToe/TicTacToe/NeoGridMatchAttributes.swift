import Foundation
import SwiftUI

#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.1, macOS 13.0, *)
struct NeoGridMatchAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var statusText: String
        var currentToken: String
        var opponentLabel: String
        var scoreX: Int
        var scoreO: Int
        var boardSummary: String
        var isYourTurn: Bool
        var isGameOver: Bool
        var turnDeadline: Date?
    }

    var matchTitle: String
}
#endif // canImport(ActivityKit)
