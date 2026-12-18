import SwiftUI

@main
struct TicTacToeApp: App {
    @StateObject private var gameManager = OnlineGameManager()
    @AppStorage("appAppearance") private var appearance = 0

    private var preferredColorScheme: ColorScheme? {
        switch appearance {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(gameManager)
                .preferredColorScheme(preferredColorScheme)
        }
    }
}
