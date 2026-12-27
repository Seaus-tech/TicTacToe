import WidgetKit
import SwiftUI

@main
struct TicTacToeWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WinStreakWidget()
        DailyPuzzleWidget()
        BossCampaignWidget()
    }
}
