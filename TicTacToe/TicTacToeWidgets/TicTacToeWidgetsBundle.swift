import WidgetKit
import SwiftUI

@main
struct TicTacToeWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WinStreakWidget()
        DailyPuzzleWidget()
        BossCampaignWidget()
        #if canImport(ActivityKit)
        if #available(iOS 16.2, macOS 13.0, *) {
            NeoGridLiveActivityWidget()
        }
        #endif
    }
}
