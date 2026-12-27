import Foundation
import Combine

#if !os(watchOS)
import GroupActivities
#endif
//
// The Game Center transport and this bridge drive the exact same
// GameViewModel hooks, so a FaceTime match behaves identically to a
// Game Center match (board config sync, first-turn vote + hardware coin flip,
// moves, rematch). Only the packet plumbing differs.
// ============================================================================

/// The Game Center transport and the SharePlay bridge below drive the exact
// same GameViewModel hooks, so a FaceTime match behaves identically to a
// Game Center match (board config sync, first-turn vote + hardware coin flip,
// moves, rematch). Only the packet plumbing differs.
nonisolated struct SharePlayEvent: Codable, Equatable, Sendable {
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

#if !os(watchOS)

@MainActor
final class SharePlayCoordinator: NSObject, ObservableObject {
    static let shared = SharePlayCoordinator()

    @Published private(set) var isSessionActive = false
    @Published private(set) var opponentName: String = "FaceTime Rival"

    var onMoveReceived: ((Int) -> Void)?
    var onOpponentDisconnected: (() -> Void)?
    var onMatchStarted: ((Bool) -> Void)?
    var onResetReceived: (() -> Void)?
    var onBoardConfigReceived: ((Int, String) -> Void)?

    private var session: GroupSession<NeoGridSharePlayActivity>?
    private var messenger: GroupSessionMessenger?
    private var subscriptions: Set<Task<Void, Never>> = []
    private var localVote: FirstTurnVote?
    private var localRandomSeed: UInt64 = 0
    private var remoteVote: FirstTurnVote?
    private var remoteRandomSeed: UInt64?
    private var localParticipantID: String = "local"
    private var remoteParticipantID: String = "remote"
    private var resolvedFirstTurn: Bool?

    private override init() {
        super.init()
    }

    // MARK: - Starting / joining

    func startSharing() async {
        let activity = NeoGridSharePlayActivity()
        do {
            switch await activity.prepareForActivation() {
            case .activationPreferred:
                _ = try await activity.activate()
            case .activationDisabled:
                print("SharePlay activation disabled")
            case .cancelled:
                break
            @unknown default:
                break
            }
        } catch {
            print("SharePlay activation failed:", error.localizedDescription)
        }
    }

    func attachSession(_ groupSession: GroupSession<NeoGridSharePlayActivity>) {
        session = groupSession
        isSessionActive = true
        groupSession.join()

        localParticipantID = String(describing: groupSession.localParticipant)
        if let rival = groupSession.activeParticipants.first(where: {
            String(describing: $0) != String(describing: groupSession.localParticipant)
        }) {
            remoteParticipantID = String(describing: rival)
            opponentName = "FaceTime Rival"
        } else {
            opponentName = "Waiting for a rival…"
        }

        let messenger = GroupSessionMessenger(session: groupSession)
        self.messenger = messenger

        subscriptions.insert(
            Task { [weak self] in
                for await (event, _) in messenger.messages(of: SharePlayEvent.self) {
                    guard let self else { return }
                    self.handleRemote(event)
                }
            }
        )
        subscriptions.insert(
            Task { [weak self] in
                for await removed in groupSession.$activeParticipants.values {
                    guard let self else { return }
                    if removed.count <= 1 {
                        self.teardown(notifyDisconnect: true)
                    } else if let rival = removed.first(where: {
                        String(describing: $0) != String(describing: groupSession.localParticipant)
                    }) {
                        self.remoteParticipantID = String(describing: rival)
                        self.opponentName = "FaceTime Rival"
                    }
                }
            }
        )

        beginVoteRound()
    }

    func teardown(notifyDisconnect: Bool) {
        messenger = nil
        session?.leave()
        session = nil
        isSessionActive = false
        localVote = nil
        remoteVote = nil
        remoteRandomSeed = nil
        resolvedFirstTurn = nil
        subscriptions.forEach { $0.cancel() }
        subscriptions.removeAll()
        if notifyDisconnect {
            onOpponentDisconnected?()
        }
    }

    // MARK: - Outgoing traffic

    func sendMove(cellIndex: Int) {
        send(SharePlayEvent(kind: .move, cellIndex: cellIndex, boardSizeRaw: nil, gameModeRaw: nil, voteRaw: nil, randomSeed: nil))
    }

    func sendBoardConfig(boardSizeRaw: Int, gameModeRaw: String) {
        send(SharePlayEvent(kind: .boardConfig, cellIndex: nil, boardSizeRaw: boardSizeRaw, gameModeRaw: gameModeRaw, voteRaw: nil, randomSeed: nil))
    }

    func requestRematch() {
        beginVoteRound()
        send(SharePlayEvent(kind: .reset, cellIndex: nil, boardSizeRaw: nil, gameModeRaw: nil, voteRaw: nil, randomSeed: nil))
    }

    func submitFirstTurnVote(_ vote: FirstTurnVote) {
        guard localVote == nil else { return }
        let seed = RandomFirstPlay.hardwareRandomUInt64()
        localVote = vote
        localRandomSeed = seed
        send(SharePlayEvent(
            kind: .firstTurnVote,
            cellIndex: nil,
            boardSizeRaw: nil,
            gameModeRaw: nil,
            voteRaw: vote.rawValue,
            randomSeed: seed
        ))
        resolveVoteIfReady()
    }

    private func send(_ event: SharePlayEvent) {
        guard let messenger else { return }
        Task { [weak self] in
            try? await messenger.send(event)
            _ = self // keep coordinator alive for the send hop
        }
    }

    private func beginVoteRound() {
        localVote = nil
        remoteVote = nil
        remoteRandomSeed = nil
        resolvedFirstTurn = nil
    }

    private func resolveVoteIfReady() {
        guard let localVote,
              let remoteVote,
              let remoteRandomSeed,
              resolvedFirstTurn == nil else { return }

        let decision = RandomFirstPlay.resolve(
            localVote: localVote,
            remoteVote: remoteVote,
            localRandom: localRandomSeed,
            remoteRandom: remoteRandomSeed,
            localPlayerID: localParticipantID,
            remotePlayerID: remoteParticipantID
        )
        resolvedFirstTurn = decision.localIsFirst
        onMatchStarted?(decision.localIsFirst)
    }

    // MARK: - Incoming traffic

    private func handleRemote(_ event: SharePlayEvent) {
        switch event.kind {
        case .move:
            if let cell = event.cellIndex {
                onMoveReceived?(cell)
            }
        case .reset:
            beginVoteRound()
            onResetReceived?()
        case .boardConfig:
            if let sizeRaw = event.boardSizeRaw, let modeRaw = event.gameModeRaw {
                onBoardConfigReceived?(sizeRaw, modeRaw)
            }
        case .firstTurnVote:
            if let voteRaw = event.voteRaw,
               let vote = FirstTurnVote(rawValue: voteRaw),
               let seed = event.randomSeed {
                remoteVote = vote
                remoteRandomSeed = seed
                resolveVoteIfReady()
            }
        }
    }
}

/// The GroupActivity that advertises a NEO-GRID FaceTime match in the
/// SharePlay sheet and the FaceTime interstitial.
nonisolated struct NeoGridSharePlayActivity: GroupActivity {
    var metadata: GroupActivityMetadata {
        var info = GroupActivityMetadata()
        info.title = "NEO-GRID Match"
        info.subtitle = "Live Tic-Tac-Toe over FaceTime"
        info.type = .generic
        return info
    }
}

/// Observes FaceTime sessions while the studio is open so a rival tapping
/// "Join NEO-GRID Match" during a call snaps this device into the game.
@MainActor
final class SharePlayInvitationObserver: ObservableObject {
    static let shared = SharePlayInvitationObserver()

    private var tasks: Set<Task<Void, Never>> = []

    private init() {}

    func startObserving(onJoin: @escaping (GroupSession<NeoGridSharePlayActivity>) -> Void) {
        tasks.insert(
            Task { [weak self] in
                for await session in NeoGridSharePlayActivity.sessions() {
                    guard let self else { return }
                    await MainActor.run {
                        _ = self
                        onJoin(session)
                    }
                }
            }
        )
    }

    func stopObserving() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }
}

#endif // !os(watchOS)
