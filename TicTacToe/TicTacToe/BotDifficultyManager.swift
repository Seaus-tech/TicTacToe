#if canImport(SwiftUI)
import SwiftUI
#else
import SwiftCrossUI
import DefaultBackend
#endif

import GameKit
import Combine

@MainActor
class BotDifficultyManager: ObservableObject {
    @Published var selectedLevel: Int = 1
    
    private let saveName = "com.seaustech.neogrid.botlevel"
    private let localLevelKey = "com.seaustech.neogrid.localBotLevel"
    
    init() {
        fetchDifficulty()
    }
    
    // MARK: - Save Layer with Automatic Local Fallback
    func saveDifficultyToCloud(level: Int) {
        self.selectedLevel = level
        
        guard GKLocalPlayer.local.isAuthenticated else {
            saveToLocalStorage(level: level)
            return
        }
        
        #if !os(watchOS) && !os(tvOS)
        let levelData = Data(String(level).utf8)
        GKLocalPlayer.local.saveGameData(levelData, withName: saveName) { [weak self] _, error in
            guard let self = self else { return }
            if let error = error {
                print("⚠️ Game Center Cloud Sync skipped: \(error.localizedDescription)")
                Task { @MainActor in self.saveToLocalStorage(level: level) }
            }
        }
        #else
        saveToLocalStorage(level: level)
        #endif
    }
    
    // MARK: - Fetch Layer with Automatic Cross-Check
    func fetchDifficulty() {
        let localSavedLevel = UserDefaults.standard.integer(forKey: localLevelKey)
        if localSavedLevel >= 1 && localSavedLevel <= 5 {
            self.selectedLevel = localSavedLevel
        }
        
        guard GKLocalPlayer.local.isAuthenticated else { return }
        
        #if !os(watchOS) && !os(tvOS)
        GKLocalPlayer.local.fetchSavedGames { [weak self] savedGames, error in
            guard let self = self,
                  let savedGame = savedGames?.first(where: { $0.name == self.saveName }) else { return }
            savedGame.loadData { data, error in
                if let data = data,
                   let levelString = String(data: data, encoding: .utf8),
                   let levelInt = Int(levelString) {
                    DispatchQueue.main.async {
                        self.selectedLevel = levelInt
                        UserDefaults.standard.set(levelInt, forKey: self.localLevelKey)
                    }
                }
            }
        }
#endif // !os(watchOS) && !os(tvOS)
    }
    
    // MARK: - Helper Methods
    private func saveToLocalStorage(level: Int) {
        UserDefaults.standard.set(level, forKey: localLevelKey)
        print("💾 Local Storage Synced: Tier \(level) locked into local app preferences container.")
    }
}

