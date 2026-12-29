import SwiftUI
import AppIntents

#if os(macOS)
private struct NewGameActionKey: FocusedValueKey {
    typealias Value = () -> Void
}

private struct UndoMoveActionKey: FocusedValueKey {
    typealias Value = () -> Void
}

private struct CanUndoMoveKey: FocusedValueKey {
    typealias Value = Bool
}

extension FocusedValues {
    var newGameAction: (() -> Void)? {
        get { self[NewGameActionKey.self] }
        set { self[NewGameActionKey.self] = newValue }
    }

    var undoMoveAction: (() -> Void)? {
        get { self[UndoMoveActionKey.self] }
        set { self[UndoMoveActionKey.self] = newValue }
    }

    var canUndoMove: Bool? {
        get { self[CanUndoMoveKey.self] }
        set { self[CanUndoMoveKey.self] = newValue }
    }
}

private struct GameCommands: Commands {
    @FocusedValue(\.newGameAction) private var newGameAction
    @FocusedValue(\.undoMoveAction) private var undoMoveAction
    @FocusedValue(\.canUndoMove) private var canUndoMove

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Game") {
                newGameAction?()
            }
            .keyboardShortcut("n", modifiers: .command)
            .disabled(newGameAction == nil)
        }

        CommandMenu("Game") {
            Button("Undo Move") {
                undoMoveAction?()
            }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(canUndoMove != true)
        }
    }
}
#endif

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
        #if os(macOS)
        .commands {
            GameCommands()
        }
        #endif
    }
}
