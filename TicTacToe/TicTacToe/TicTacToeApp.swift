#if canImport(SwiftUI)
import SwiftUI
import Combine

@main
struct TicTacToeApp: App {
    @StateObject private var gameManager = OnlineGameManager()
    @AppStorage("appAppearance") private var appearance = 0

    private var preferredScheme: ColorScheme? {
        switch appearance { case 1: .light; case 2: .dark; default: nil }
    }

    var body: some Scene {
        WindowGroup {
            #if os(watchOS)
            WatchContentView()
            #elseif os(tvOS)
            TVContentView()
            #elseif os(visionOS)
            VisionContentView()
                .environmentObject(gameManager)
                .preferredColorScheme(preferredScheme)
            #else
            // iOS + macOS
            ContentView()
                .environmentObject(gameManager)
                .preferredColorScheme(preferredScheme)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 680, height: 600)
        .windowResizability(.contentMinSize)
        #endif
    }
}

#else
import SwiftCrossUI
import DefaultBackend

@main
struct TicTacToeApp: App {
    var body: some Scene {
        WindowGroup("NEO-GRID") {
            WindowsContentView()
        }
    }
}
#endif
