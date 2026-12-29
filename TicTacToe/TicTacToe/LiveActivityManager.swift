import Foundation

#if canImport(ActivityKit)
import ActivityKit

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var currentActivityID: String?

    private init() {}

    func syncMatch(
        statusText: String,
        currentToken: String,
        opponentLabel: String,
        scoreX: Int,
        scoreO: Int,
        boardSummary: String,
        isYourTurn: Bool,
        isGameOver: Bool,
        moveCount: Int,
        turnDeadline: Date?
    ) {
        if #available(iOS 16.2, macOS 13.0, *) {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

            let state = NeoGridMatchAttributes.ContentState(
                statusText: statusText,
                currentToken: currentToken,
                opponentLabel: opponentLabel,
                scoreX: scoreX,
                scoreO: scoreO,
                boardSummary: boardSummary,
                isYourTurn: isYourTurn,
                isGameOver: isGameOver,
                turnDeadline: turnDeadline
            )
            let content = ActivityContent(state: state, staleDate: turnDeadline?.addingTimeInterval(30))

            if let existing = Activity<NeoGridMatchAttributes>.activities.first(where: { $0.id == currentActivityID })
                ?? Activity<NeoGridMatchAttributes>.activities.first {
                currentActivityID = existing.id
                Task {
                    if isGameOver {
                        await existing.end(content, dismissalPolicy: .after(.now + 8))
                        await MainActor.run { self.currentActivityID = nil }
                    } else {
                        await existing.update(content)
                    }
                }
            } else if !isGameOver && moveCount > 0 {
                let attributes = NeoGridMatchAttributes(matchTitle: "NEO-GRID")
                do {
                    let activity = try Activity.request(
                        attributes: attributes,
                        content: content,
                        pushType: nil
                    )
                    currentActivityID = activity.id
                } catch {
                    print("Live Activity start error:", error.localizedDescription)
                }
            }
        }
    }

    func endAll() {
        if #available(iOS 16.2, macOS 13.0, *) {
            Task {
                for activity in Activity<NeoGridMatchAttributes>.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
                await MainActor.run { self.currentActivityID = nil }
            }
        }
    }
}
#endif // canImport(ActivityKit)
