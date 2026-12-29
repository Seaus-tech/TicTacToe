import Foundation
import GameKit
import SwiftUI
import Combine

#if os(iOS) || os(tvOS) || os(visionOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

nonisolated private struct OnlinePacket: Codable {
    enum Kind: String, Codable {
        case move
        case reset
        case boardConfig
        case firstTurnVote
    }
    let kind: Kind
    let cellIndex: Int?
    let boardSizeRaw: Int?
    let gameModeRaw: String?
    let voteRaw: String?
    let randomSeed: UInt64?
}

@MainActor
final class OnlineGameManager: NSObject, ObservableObject {
    @Published var isPlayerAuthenticated: Bool = false
    #if os(watchOS)
    @Published var currentMatch: GKTurnBasedMatch? = nil
    #else
    @Published var currentMatch: GKMatch? = nil
    #endif
    @Published var isSearchingWatchMatch: Bool = false
    @Published var watchMatchError: String? = nil
    @Published var opponentName: String = "Opponent"
    @Published var pendingIsFirst: Bool? = nil

    @Published var showFirstTurnVote: Bool = false
    @Published var localVote: FirstTurnVote? = nil
    @Published var remoteVote: FirstTurnVote? = nil
    @Published var resolvedFirstTurn: FirstTurnDecision? = nil

    var onMoveReceived: ((Int) -> Void)?
    var onOpponentDisconnected: (() -> Void)?
    var onMatchStarted: ((Bool) -> Void)?
    var onResetReceived: (() -> Void)?
    var onBoardConfigReceived: ((Int, String) -> Void)?

    private var localRandomSeed: UInt64 = 0
    private var remoteRandomSeed: UInt64? = nil
    private var remotePlayerID: String = ""
    private let leaderboardID = "com.SeausTech.TicTacToe.highscore"
    private let ratingLeaderboardID = "com.SeausTech.TicTacToe.rating"

    // SharePlay transport — nil on watchOS or when GroupActivities unavailable
    #if canImport(GroupActivities)
    @available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *)
    private(set) lazy var sharePlay: SharePlayManager = {
        let mgr = SharePlayManager()
        mgr.onMoveReceived        = { [weak self] idx in self?.onMoveReceived?(idx) }
        mgr.onResetReceived       = { [weak self] in self?.onResetReceived?() }
        mgr.onBoardConfigReceived = { [weak self] size, mode in self?.onBoardConfigReceived?(size, mode) }
        mgr.onSessionStarted      = { [weak self] isFirst in self?.onMatchStarted?(isFirst) }
        mgr.onSessionEnded        = { [weak self] in self?.onOpponentDisconnected?() }
        return mgr
    }()
    #endif

    override init() {
        super.init()
        authenticatePlayer()
        #if canImport(GroupActivities)
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *) {
            sharePlay.observeIncomingSessions()
        }
        #endif
    }

    func authenticatePlayer() {
        let localPlayer = GKLocalPlayer.local
        #if os(watchOS)
        localPlayer.authenticateHandler = { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if localPlayer.isAuthenticated {
                    self.isPlayerAuthenticated = true
                    localPlayer.unregisterAllListeners()
                    localPlayer.register(self)
                } else {
                    self.isPlayerAuthenticated = false
                    if let error {
                        print("watchOS Game Center auth error:", error.localizedDescription)
                    }
                }
            }
        }
        #else
        localPlayer.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let viewController {
                    self.presentViewController(viewController)
                    return
                }
                if localPlayer.isAuthenticated {
                    self.isPlayerAuthenticated = true
                    localPlayer.unregisterAllListeners()
                    localPlayer.register(self)
                } else {
                    self.isPlayerAuthenticated = false
                    if let error {
                        print("Game Center auth error:", error.localizedDescription)
                    }
                }
            }
        }
        #endif
    }

    // MARK: - Headless watchOS Matchmaking (Turn-Based on watchOS, GKMatchmaker elsewhere)

    func startWatchMatchmaking() {
        guard isPlayerAuthenticated else {
            watchMatchError = "Sign in to Game Center on paired iPhone or Apple ID."
            authenticatePlayer()
            return
        }
        guard !isSearchingWatchMatch else { return }
        isSearchingWatchMatch = true
        watchMatchError = nil

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = "Play TicTacToe: NEO-GRID from Apple Watch!"

        #if os(watchOS)
        GKTurnBasedMatch.find(for: request) { [weak self] match, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.isSearchingWatchMatch else { return }
                self.isSearchingWatchMatch = false
                if let error {
                    self.watchMatchError = error.localizedDescription
                    return
                }
                if let match {
                    self.configureTurnBasedMatch(match)
                }
            }
        }
        #else
        GKMatchmaker.shared().findMatch(for: request) { [weak self] match, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSearchingWatchMatch = false
                if let error {
                    self.watchMatchError = error.localizedDescription
                    return
                }
                if let match {
                    self.configureMatch(match)
                }
            }
        }
        #endif
    }

    func cancelWatchMatchmaking() {
        #if os(watchOS)
        isSearchingWatchMatch = false
        watchMatchError = nil
        #else
        GKMatchmaker.shared().cancel()
        isSearchingWatchMatch = false
        #endif
    }

    func disconnectCurrentMatch() {
        #if os(watchOS)
        if let match = currentMatch {
            let isMyTurn = match.currentParticipant?.player == GKLocalPlayer.local
            if match.status == .open || match.status == .matching {
                if isMyTurn {
                    let nextParticipants = match.participants.filter {
                        $0 != match.currentParticipant && $0.status != .done
                    }
                    if !nextParticipants.isEmpty {
                        match.participantQuitInTurn(
                            with: .quit,
                            nextParticipants: nextParticipants,
                            turnTimeout: GKTurnTimeoutDefault,
                            match: match.matchData ?? Data()
                        ) { _ in }
                    }
                } else {
                    match.participantQuitOutOfTurn(with: .quit) { _ in }
                }
            }
        }
        currentMatch = nil
        remotePlayerID = ""
        #else
        currentMatch?.disconnect()
        currentMatch = nil
        #endif
        pendingIsFirst = nil
        showFirstTurnVote = false
        localVote = nil
        remoteVote = nil
        resolvedFirstTurn = nil
    }

    // MARK: - System Matchmaker & Leaderboards (non-watchOS)

    func presentMatchmakerInterface() {
        #if !os(watchOS)
        guard isPlayerAuthenticated else {
            authenticatePlayer()
            return
        }
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = "Play TicTacToe: NEO-GRID with me!"

        guard let vc = GKMatchmakerViewController(matchRequest: request) else { return }
        vc.matchmakerDelegate = self
        presentViewController(vc)
        #endif
    }

    func presentLeaderboard() {
        #if !os(watchOS)
        guard isPlayerAuthenticated else { return }
        #if os(tvOS)
        if #available(tvOS 18.0, *) {
            GKAccessPoint.shared.trigger(
                leaderboardID: leaderboardID,
                playerScope: .global,
                timeScope: .allTime
            ) {}
            return
        }
        #endif
        let vc = GKGameCenterViewController(leaderboardID: leaderboardID, playerScope: .global, timeScope: .allTime)
        vc.gameCenterDelegate = self
        presentViewController(vc)
        #endif
    }

    func presentRatingLeaderboard() {
        #if !os(watchOS)
        guard isPlayerAuthenticated else { return }
        #if os(tvOS)
        if #available(tvOS 18.0, *) {
            GKAccessPoint.shared.trigger(
                leaderboardID: ratingLeaderboardID,
                playerScope: .global,
                timeScope: .allTime
            ) {}
            return
        }
        #endif
        let vc = GKGameCenterViewController(leaderboardID: ratingLeaderboardID, playerScope: .global, timeScope: .allTime)
        vc.gameCenterDelegate = self
        presentViewController(vc)
        #endif
    }

    // MARK: - Scores & Achievements (Cross-platform including watchOS)

    func submitScore(_ score: Int) {
        guard isPlayerAuthenticated else { return }
        GKLeaderboard.submitScore(
            score,
            context: 0,
            player: GKLocalPlayer.local,
            leaderboardIDs: [leaderboardID]
        ) { error in
            if let error {
                print("Leaderboard submit error:", error.localizedDescription)
            }
        }
    }

    func submitRating(_ rating: Int) {
        guard isPlayerAuthenticated else { return }
        GKLeaderboard.submitScore(
            rating,
            context: 0,
            player: GKLocalPlayer.local,
            leaderboardIDs: [ratingLeaderboardID]
        ) { error in
            if let error {
                print("Rating leaderboard submit error:", error.localizedDescription)
            }
        }
    }

    func reportMatchAchievements(didWin: Bool, botLevel: Int, boardDimension: Int, winStreak: Int, isOnline: Bool) {
        guard isPlayerAuthenticated else { return }
        var toReport: [GKAchievement] = []
        func unlock(_ id: String) {
            let ach = GKAchievement(identifier: id)
            ach.percentComplete = 100.0
            #if !os(watchOS)
            ach.showsCompletionBanner = true
            #endif
            toReport.append(ach)
        }
        if didWin {
            unlock("com.SeausTech.TicTacToe.firstwin")
            if !isOnline && botLevel == 5 { unlock("com.SeausTech.TicTacToe.beatmaster") }
            if boardDimension >= 12 { unlock("com.SeausTech.TicTacToe.megagrid") }
            if winStreak >= 5 { unlock("com.SeausTech.TicTacToe.streak5") }
            if isOnline { unlock("com.SeausTech.TicTacToe.onlinewin") }
        }
        if !toReport.isEmpty {
            GKAchievement.report(toReport) { _ in }
        }
    }

    // MARK: - Match Packets & First-Turn Vote

    func submitFirstTurnVote(_ vote: FirstTurnVote) {
        guard localVote == nil else { return }
        let seed = RandomFirstPlay.hardwareRandomUInt64()
        localVote = vote
        localRandomSeed = seed

        sendPacket(
            OnlinePacket(
                kind: .firstTurnVote,
                cellIndex: nil,
                boardSizeRaw: nil,
                gameModeRaw: nil,
                voteRaw: vote.rawValue,
                randomSeed: seed
            )
        )
        evaluateFirstTurnIfReady()
    }

    func requestNewVoteSession() {
        beginVoteRound()
        sendPacket(
        OnlinePacket(
        kind: .reset,
        cellIndex: nil,
        boardSizeRaw: nil,
        gameModeRaw: nil,
        voteRaw: nil,
        randomSeed: nil
        )
        )
        #if canImport(GroupActivities)
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *) {
        if sharePlay.isSessionActive { sharePlay.sendReset() }
        }
        #endif
        }
        func sendGameMove(cellIndex: Int) {
        sendPacket(
        OnlinePacket(
        kind: .move,
        cellIndex: cellIndex,
        boardSizeRaw: nil,
        gameModeRaw: nil,
        voteRaw: nil,
        randomSeed: nil
        )
        )
        #if canImport(GroupActivities)
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *) {
        if sharePlay.isSessionActive { sharePlay.sendMove(cellIndex: cellIndex) }
        }
        #endif
        }
        func sendBoardConfig(boardSizeRaw: Int, gameModeRaw: String) {
        sendPacket(
        OnlinePacket(
        kind: .boardConfig,
        cellIndex: nil,
        boardSizeRaw: boardSizeRaw,
        gameModeRaw: gameModeRaw,
        voteRaw: nil,
        randomSeed: nil
        )
        )
        #if canImport(GroupActivities)
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *) {
        if sharePlay.isSessionActive { sharePlay.sendBoardConfig(boardSizeRaw: boardSizeRaw, gameModeRaw: gameModeRaw) }
        }
        #endif
        }
        func startSharePlayMatch(boardSizeRaw: Int, gameModeRaw: String) {
        #if canImport(GroupActivities)
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *) {
        sharePlay.startActivity(boardSizeRaw: boardSizeRaw, gameModeRaw: gameModeRaw)
        }
        #endif
        }
    private nonisolated static func playerIdentifier(for player: GKPlayer) -> String {
        #if os(watchOS)
        return player.alias.isEmpty ? player.displayName : player.alias
        #else
        return player.gamePlayerID
        #endif
    }

    private func sendPacket(_ packet: OnlinePacket) {
        guard let data = try? JSONEncoder().encode(packet) else { return }
        #if os(watchOS)
        guard let match = currentMatch else { return }
        guard match.currentParticipant?.player == GKLocalPlayer.local else { return }

        let otherParticipants = match.participants.filter {
            $0 != match.currentParticipant && $0.status != .done
        }
        if (packet.kind == .move || packet.kind == .firstTurnVote || packet.kind == .reset),
           !otherParticipants.isEmpty {
            match.endTurn(
                withNextParticipants: otherParticipants,
                turnTimeout: GKTurnTimeoutDefault,
                match: data
            ) { [weak self] error in
                if let error {
                    Task { @MainActor [weak self] in
                        self?.watchMatchError = error.localizedDescription
                    }
                }
            }
        } else {
            match.saveCurrentTurn(withMatch: data) { [weak self] error in
                if let error {
                    Task { @MainActor [weak self] in
                        self?.watchMatchError = error.localizedDescription
                    }
                }
            }
        }
        #else
        guard let match = currentMatch, !match.players.isEmpty else { return }
        try? match.sendData(toAllPlayers: data, with: .reliable)
        #endif
    }

    private func beginVoteRound() {
        localVote = nil
        remoteVote = nil
        remoteRandomSeed = nil
        resolvedFirstTurn = nil
        pendingIsFirst = nil
        showFirstTurnVote = true
    }

    private func evaluateFirstTurnIfReady() {
        guard let localVote, let remoteVote, let remoteRandomSeed, resolvedFirstTurn == nil else { return }
        let localID = Self.playerIdentifier(for: GKLocalPlayer.local)
        let decision = RandomFirstPlay.resolve(
            localVote: localVote,
            remoteVote: remoteVote,
            localRandom: localRandomSeed,
            remoteRandom: remoteRandomSeed,
            localPlayerID: localID,
            remotePlayerID: remotePlayerID
        )
        resolvedFirstTurn = decision
        pendingIsFirst = decision.localIsFirst
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            guard let self else { return }
            self.showFirstTurnVote = false
            self.onMatchStarted?(decision.localIsFirst)
        }
    }

    private func handleReceivedPacket(_ packet: OnlinePacket, opponentDisplayName: String, opponentID: String) {
        self.opponentName = opponentDisplayName
        self.remotePlayerID = opponentID
        switch packet.kind {
        case .move:
            if self.showFirstTurnVote {
                self.showFirstTurnVote = false
                self.pendingIsFirst = false
                self.onMatchStarted?(false)
            }
            if let cell = packet.cellIndex {
                self.onMoveReceived?(cell)
            }
        case .reset:
            self.beginVoteRound()
            self.onResetReceived?()
        case .boardConfig:
            if let sizeRaw = packet.boardSizeRaw, let modeRaw = packet.gameModeRaw {
                self.onBoardConfigReceived?(sizeRaw, modeRaw)
            }
        case .firstTurnVote:
            if let voteRaw = packet.voteRaw,
               let vote = FirstTurnVote(rawValue: voteRaw),
               let seed = packet.randomSeed {
                self.remoteVote = vote
                self.remoteRandomSeed = seed
                if !self.showFirstTurnVote && self.resolvedFirstTurn == nil {
                    self.showFirstTurnVote = true
                }
                self.evaluateFirstTurnIfReady()
            }
        }
    }

    #if os(watchOS)
    private func configureTurnBasedMatch(_ match: GKTurnBasedMatch) {
        self.currentMatch = match
        if let remotePlayer = match.participants
            .compactMap(\.player)
            .first(where: { $0 != GKLocalPlayer.local }) {
            self.opponentName = remotePlayer.displayName
            self.remotePlayerID = Self.playerIdentifier(for: remotePlayer)
        }
        if !self.showFirstTurnVote && self.resolvedFirstTurn == nil {
            self.beginVoteRound()
        }
    }
    #else
    private func configureMatch(_ match: GKMatch) {
        self.currentMatch = match
        match.delegate = self
        if let remotePlayer = match.players.first {
            self.opponentName = remotePlayer.displayName
            self.remotePlayerID = remotePlayer.gamePlayerID
            if !self.showFirstTurnVote && self.resolvedFirstTurn == nil {
                self.beginVoteRound()
            }
        }
    }
    #endif
        #if os(iOS) || os(tvOS) || os(visionOS)
        private func presentViewController(_ vc: UIViewController) {
        guard let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive }),
        let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
        return
        }
        var top = root
        while let presented = top.presentedViewController {
        top = presented
        }
        top.present(vc, animated: true)
        }
        #elseif os(macOS)
        private var activeSheetWindow: NSWindow?
        private func presentViewController(_ vc: NSViewController) {
        let hostWindow = NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first
        let sheet = NSWindow(contentViewController: vc)
        sheet.title = "Game Center"
        sheet.styleMask = [.titled, .closable]
        sheet.setContentSize(NSSize(width: 560, height: 460))
        self.activeSheetWindow = sheet
        if let hostWindow {
        hostWindow.beginSheet(sheet)
        } else {
        sheet.center()
        sheet.makeKeyAndOrderFront(nil)
        }
        }
        private func dismissMacSheet(_ vc: NSViewController) {
        if let sheet = activeSheetWindow {
        if let parent = sheet.sheetParent {
        parent.endSheet(sheet)
        } else {
        sheet.close()
        }
        activeSheetWindow = nil
        } else {
        GKDialogController.shared().dismiss(vc)
        }
        }
        #else
        private func presentViewController(_ vc: Any) {}
        #endif
        }
extension OnlineGameManager: GKLocalPlayerListener {
    #if !os(watchOS)
    nonisolated func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard let vc = GKMatchmakerViewController(invite: invite) else { return }
            vc.matchmakerDelegate = self
            self.presentViewController(vc)
        }
    }

    nonisolated func player(_ player: GKPlayer, didRequestMatchWithRecipients recipientPlayers: [GKPlayer]) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let request = GKMatchRequest()
            request.recipients = recipientPlayers
            request.minPlayers = 2
            request.maxPlayers = 2
            guard let vc = GKMatchmakerViewController(matchRequest: request) else { return }
            vc.matchmakerDelegate = self
            self.presentViewController(vc)
        }
    }
    #else
    nonisolated func player(_ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool) {
        let remoteParticipant = match.participants.first { participant in
            guard let p = participant.player else { return false }
            return p != GKLocalPlayer.local
        }
        let remoteDidQuit = remoteParticipant.map { $0.status == .done && $0.matchOutcome == .quit } ?? false
        let opponentDisplayName = remoteParticipant?.player?.displayName
        let opponentID = remoteParticipant?.player.map { Self.playerIdentifier(for: $0) }
        nonisolated(unsafe) let matchRef = match

        match.loadMatchData { [weak self] data, error in
            let packet = data.flatMap { try? JSONDecoder().decode(OnlinePacket.self, from: $0) }
            let errorMessage = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                if remoteDidQuit {
                    self.showFirstTurnVote = false
                    self.onOpponentDisconnected?()
                    return
                }

                self.currentMatch = matchRef
                self.isSearchingWatchMatch = false
                if let errorMessage {
                    self.watchMatchError = errorMessage
                }
                if let packet {
                    self.handleReceivedPacket(
                        packet,
                        opponentDisplayName: opponentDisplayName ?? self.opponentName,
                        opponentID: opponentID ?? self.remotePlayerID
                    )
                } else {
                    self.configureTurnBasedMatch(matchRef)
                }
            }
        }
    }

    nonisolated func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
        let matchID = match.matchID
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.currentMatch?.matchID == matchID {
                self.showFirstTurnVote = false
                self.onOpponentDisconnected?()
            }
        }
    }

    nonisolated func player(_ player: GKPlayer, wantsToQuitMatch match: GKTurnBasedMatch) {
        let matchID = match.matchID
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.currentMatch?.matchID == matchID {
                self.disconnectCurrentMatch()
            }
        }
    }
    #endif
}

#if !os(watchOS)
extension OnlineGameManager: GKMatchmakerViewControllerDelegate {
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor [weak self] in
            #if os(macOS)
            self?.dismissMacSheet(viewController)
            #else
            viewController.dismiss(animated: true)
            #endif
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            #if os(macOS)
            self?.dismissMacSheet(viewController)
            #else
            viewController.dismiss(animated: true)
            #endif
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        Task { @MainActor [weak self] in
            #if os(macOS)
            self?.dismissMacSheet(viewController)
            #else
            viewController.dismiss(animated: true)
            #endif
            self?.configureMatch(match)
        }
    }
}

extension OnlineGameManager: GKMatchDelegate {
    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        guard let packet = try? JSONDecoder().decode(OnlinePacket.self, from: data) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.handleReceivedPacket(
                packet,
                opponentDisplayName: player.displayName,
                opponentID: player.gamePlayerID
            )
        }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch state {
            case .connected:
                self.opponentName = player.displayName
                self.remotePlayerID = player.gamePlayerID
                if self.currentMatch == nil {
                    self.configureMatch(match)
                } else if !self.showFirstTurnVote && self.resolvedFirstTurn == nil {
                    self.beginVoteRound()
                }
            case .disconnected:
                if match.expectedPlayerCount == 0 {
                    self.showFirstTurnVote = false
                    self.onOpponentDisconnected?()
                }
            default:
                break
            }
        }
    }
}

extension OnlineGameManager: GKGameCenterControllerDelegate {
    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor [weak self] in
            #if os(macOS)
            self?.dismissMacSheet(gameCenterViewController)
            #else
            gameCenterViewController.dismiss(animated: true)
            #endif
        }
    }
}
#endif // !os(watchOS)
