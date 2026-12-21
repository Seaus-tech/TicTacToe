import SwiftUI
import AppIntents

@main
struct TicTacToeApp: App {
    @StateObject private var gameManager = OnlineGameManager()
    @AppStorage("appAppearance") private var appearance = 0

    init() {
        #if !os(visionOS)
        if #available(iOS 17.0, macOS 14.0, watchOS 10.0, tvOS 17.0, *) {
            TicTacToeSiriShortcuts.updateAppShortcutParameters()
        }
        #endif
    }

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

