// TicTacToeWidgetsBundle.swift
// TicTacToeWidgets
//
// Single @main entry point for the Widget Extension target.
// All widget implementations live in TicTacToeWidgets.swift.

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
