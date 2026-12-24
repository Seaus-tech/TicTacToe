// SharePlayTransport.swift
// TicTacToe
//
// A GroupActivities transport layer that reuses the existing OnlinePacket
// encode/decode and GameViewModel.receiveOnlineMove path.
//
// Architecture:
//   • NeoGridActivity  — the GroupActivity that FaceTime picks up
//   • SharePlayManager — owned by OnlineGameManager; handles session lifecycle
//                        and routes incoming messages to the same callbacks
//                        (onMoveReceived, onResetReceived, etc.) that GKMatch uses
//
// Platform availability: GroupActivities requires iOS 15+/macOS 12+/tvOS 15+.
// The entire file is guarded with canImport(GroupActivities) so it compiles
// cleanly on watchOS and older SDK targets without conditional compilation
// clutter at the call sites.

#if canImport(GroupActivities)
import GroupActivities
import Foundation
import Combine

// ============================================================================
// MARK: - GroupActivity definition
// ============================================================================

/// The activity advertised to FaceTime / SharePlay.
/// One instance is created per match; the board config (size + mode) is encoded
/// in the metadata so both sides start from the same configuration.
@available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *)
struct NeoGridActivity: GroupActivity {

    struct Metadata: Codable {
        let boardSizeRaw: Int
        let gameModeRaw: String
    }

    var metadata: GroupActivityMetadata {
        var m = GroupActivityMetadata()
        m.title = "NEO-GRID TicTacToe"
        m.subtitle = "Play TicTacToe over FaceTime"
        m.type = .generic
        return m
    }

    // Board configuration carried inside the activity so both peers agree
    // on grid size and ruleset before the first move is sent.
    let boardSizeRaw: Int
    let gameModeRaw: String

    init(boardSizeRaw: Int = 3, gameModeRaw: String = "Classic") {
        self.boardSizeRaw = boardSizeRaw
        self.gameModeRaw = gameModeRaw
    }
}

// ============================================================================
// MARK: - Message envelope (reuses existing OnlinePacket fields)
// ============================================================================

/// Thin Codable wrapper transmitted over the GroupSession messenger.
/// Field names and semantics are identical to OnlinePacket so the same
/// receive-side switch statement handles both transports.
@available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *)
struct SharePlayMessage: Codable {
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

// ============================================================================
// MARK: - SharePlayManager
// ============================================================================

/// Manages a single GroupSession<NeoGridActivity> lifetime.
/// Owned as an optional property of OnlineGameManager and activated when the
/// user starts a SharePlay session instead of a GKMatch.
@available(iOS 15.0, macOS 12.0, tvOS 15.0, visionOS 1.0, *)
@MainActor
final class SharePlayManager: ObservableObject {

    // ---- State -------------------------------------------------------
    @Published var isSessionActive: Bool = false
    @Published var participantName: String = "FaceTime Opponent"

    // ---- Callbacks (same signatures as OnlineGameManager's closures) --
    var onMoveReceived: ((Int) -> Void)?
    var onResetReceived: (() -> Void)?
    var onBoardConfigReceived: ((Int, String) -> Void)?
    var onSessionEnded: (() -> Void)?
    var onSessionStarted: ((Bool) -> Void)?  // isFirst: Bool

    // ---- Internals ---------------------------------------------------
    private var session: GroupSession<NeoGridActivity>?
    private var messenger: GroupSessionMessenger?
    private var tasks = Set<AnyCancellable>()
    private var messageTasks: [Task<Void, Never>] = []

    // ----------------------------------------------------------------
    // MARK: Activity lifecycle
    // ----------------------------------------------------------------

    /// Call this to propose a SharePlay session. On iOS the system sheet will
    /// appear; on macOS it integrates with the FaceTime window.
    func startActivity(boardSizeRaw: Int, gameModeRaw: String) {
        Task {
            let activity = NeoGridActivity(boardSizeRaw: boardSizeRaw, gameModeRaw: gameModeRaw)
            switch await activity.prepareForActivation() {
            case .activationPreferred:
                _ = try? await activity.activate()
            case .activationDisabled:
                break
            default:
                break
            }
        }
    }

    /// Subscribe to incoming GroupSession<NeoGridActivity> objects.
    /// Call once from OnlineGameManager.init / onAppear.
    func observeIncomingSessions() {
        Task {
            for await incomingSession in NeoGridActivity.sessions() {
                await configureSession(incomingSession)
            }
        }
    }

    // ----------------------------------------------------------------
    // MARK: Session configuration
    // ----------------------------------------------------------------

    private func configureSession(_ newSession: GroupSession<NeoGridActivity>) async {
        // Tear down any previous session first
        await endSession()

        session = newSession
        let msg = GroupSessionMessenger(session: newSession)
        messenger = msg
        isSessionActive = true

        // Board config is embedded in the activity metadata
        let activity = newSession.activity
        onBoardConfigReceived?(activity.boardSizeRaw, activity.gameModeRaw)

        // Decide first-turn order: lowest participant ID goes first (deterministic)
        let localID = newSession.localParticipant.id.uuidString
        let allIDs = newSession.activeParticipants.map { $0.id.uuidString }.sorted()
        let isFirst = (allIDs.first == localID)

        // Pick a display name from the first remote participant if available
        let remotes = newSession.activeParticipants.filter { $0.id != newSession.localParticipant.id }
        if let first = remotes.first {
            participantName = first.id.uuidString.prefix(8).description
        }

        // Watch for participant changes (someone leaves)
        newSession.$activeParticipants
            .sink { [weak self] participants in
                guard let self else { return }
                // If only 1 participant remains (us), session is effectively over
                if participants.count < 2 {
                    Task { await self.endSession() }
                }
            }
            .store(in: &tasks)

        // Watch for state changes
        newSession.$state
            .sink { [weak self] state in
                guard let self else { return }
                if case .invalidated = state {
                    Task { await self.endSession() }
                }
            }
            .store(in: &tasks)

        // Start receiving messages
        let receiveTask = Task { [weak self, msg] in
            do {
                for try await (message, _) in msg.messages(of: SharePlayMessage.self) {
                    await self?.handleIncoming(message)
                }
            } catch {
                // Messenger closed — session ended
                await self?.endSession()
            }
        }
        messageTasks.append(receiveTask)

        // Join the session and notify app
        newSession.join()
        onSessionStarted?(isFirst)
    }

    // ----------------------------------------------------------------
    // MARK: Incoming message routing
    // ----------------------------------------------------------------

    private func handleIncoming(_ message: SharePlayMessage) {
        switch message.kind {
        case .move:
            if let cell = message.cellIndex {
                onMoveReceived?(cell)
            }
        case .reset:
            onResetReceived?()
        case .boardConfig:
            if let size = message.boardSizeRaw, let mode = message.gameModeRaw {
                onBoardConfigReceived?(size, mode)
            }
        case .firstTurnVote:
            // SharePlay uses participant-ID ordering for first turn, so this
            // packet type is not used over SharePlay; silently ignore.
            break
        }
    }

    // ----------------------------------------------------------------
    // MARK: Sending
    // ----------------------------------------------------------------

    func sendMove(cellIndex: Int) {
        send(SharePlayMessage(
            kind: .move, cellIndex: cellIndex,
            boardSizeRaw: nil, gameModeRaw: nil, voteRaw: nil, randomSeed: nil))
    }

    func sendReset() {
        send(SharePlayMessage(
            kind: .reset, cellIndex: nil,
            boardSizeRaw: nil, gameModeRaw: nil, voteRaw: nil, randomSeed: nil))
    }

    func sendBoardConfig(boardSizeRaw: Int, gameModeRaw: String) {
        send(SharePlayMessage(
            kind: .boardConfig, cellIndex: nil,
            boardSizeRaw: boardSizeRaw, gameModeRaw: gameModeRaw, voteRaw: nil, randomSeed: nil))
    }

    private func send(_ message: SharePlayMessage) {
        guard let messenger else { return }
        Task {
            try? await messenger.send(message)
        }
    }

    // ----------------------------------------------------------------
    // MARK: Teardown
    // ----------------------------------------------------------------

    func endSession() async {
        messageTasks.forEach { $0.cancel() }
        messageTasks.removeAll()
        tasks.removeAll()
        session?.leave()
        session = nil
        messenger = nil
        isSessionActive = false
        onSessionEnded?()
    }
}
#endif // canImport(GroupActivities)
