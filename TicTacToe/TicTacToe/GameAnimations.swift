import SwiftUI

typealias AppAnimations = GameAnimations

enum GameAnimations {
    static let piecePlaceSpring   = Animation.spring(response: 0.34, dampingFraction: 0.72)
    static let cellHoverEase      = Animation.easeOut(duration: 0.14)
    static let botScanEase        = Animation.easeInOut(duration: 0.16)
    static let coinFlipSpring     = Animation.spring(response: 0.75, dampingFraction: 0.62)
    static let coinRevealSpring   = Animation.spring(response: 0.45, dampingFraction: 0.72)

    // ── New animation constants ────────────────────────────────────────────
    /// Win-cell celebration pulse (bounce the winning cells)
    static let winCelebration     = Animation.spring(response: 0.38, dampingFraction: 0.52)
    /// Score badge pop when value increments
    static let scorePop           = Animation.spring(response: 0.30, dampingFraction: 0.50)
    /// Chaos power-up bar slide-in / slide-out
    static let powerUpBarSlide    = Animation.spring(response: 0.42, dampingFraction: 0.75)
    /// Rematch / notification banner slide-in
    static let bannerSlide        = Animation.spring(response: 0.46, dampingFraction: 0.78)
    /// Navigation detail crossfade
    static let sectionCrossfade   = Animation.easeInOut(duration: 0.22)
    /// Status text slide transition
    static let statusSlide        = Animation.spring(response: 0.36, dampingFraction: 0.80)
    /// Power-up button arm/disarm highlight
    static let powerUpArm         = Animation.spring(response: 0.28, dampingFraction: 0.65)
    /// Ghost / Freeze badge appear
    static let badgeAppear        = Animation.spring(response: 0.32, dampingFraction: 0.60)
    /// Achievement row stagger base delay
    static let achievementBase    = Animation.spring(response: 0.44, dampingFraction: 0.70)
    /// Bot-thinking cell pulse
    static let botPulse           = Animation.easeInOut(duration: 0.52).repeatForever(autoreverses: true)
}

// ============================================================================
// MARK: - Win-Cell Celebration Modifier  (#1)
// ============================================================================

/// Pulses scale and applies a brief glow when isWinning turns true.
struct WinCelebrationModifier: ViewModifier {
    let isWinning: Bool
    let color: Color
    @State private var scale: CGFloat = 1.0
    @State private var glowOpacity: Double = 0

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .shadow(color: color.opacity(glowOpacity), radius: 12)
            .onChange(of: isWinning) { _, winning in
                guard winning else {
                    scale = 1.0
                    glowOpacity = 0
                    return
                }
                withAnimation(GameAnimations.winCelebration) {
                    scale = 1.18
                    glowOpacity = 0.85
                }
                withAnimation(GameAnimations.winCelebration.delay(0.22)) {
                    scale = 1.0
                    glowOpacity = 0.30
                }
            }
    }
}

// ============================================================================
// MARK: - Score Pop Modifier  (#2)
// ============================================================================

/// Briefly scales up a view when its tracked Int value increases.
struct ScorePopModifier: ViewModifier {
    let value: Int
    @State private var scale: CGFloat = 1.0

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onChange(of: value) { old, new in
                guard new > old else { return }
                withAnimation(GameAnimations.scorePop) { scale = 1.30 }
                withAnimation(GameAnimations.scorePop.delay(0.14)) { scale = 1.0 }
            }
    }
}

// ============================================================================
// MARK: - Bot-Thinking Pulse Modifier  (#10)
// ============================================================================

/// Softly pulses opacity when active, to indicate the bot is considering this cell.
struct BotPulseModifier: ViewModifier {
    let isActive: Bool
    @State private var pulsed: Bool = false

    func body(content: Content) -> some View {
        content
            .opacity(isActive ? (pulsed ? 0.45 : 0.85) : 1.0)
            .onChange(of: isActive) { _, active in
                if active {
                    withAnimation(GameAnimations.botPulse) { pulsed = true }
                } else {
                    pulsed = false
                }
            }
    }
}

// ============================================================================
// MARK: - Gravity Drop Modifiers
// ============================================================================

private struct GravityDropPieceModifier: ViewModifier {
    let isActive: Bool
    let rowsFallen: Int
    let cellStep: CGFloat
    let triggerID: Int
    @State private var offsetY: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(y: offsetY)
            .onChange(of: triggerID) { _, _ in
                guard isActive, rowsFallen > 0 else { return }
                offsetY = -CGFloat(rowsFallen) * cellStep
                withAnimation(.spring(response: 0.42, dampingFraction: 0.68)) {
                    offsetY = 0
                }
            }
    }
}

private struct GravityGlassStretchModifier: ViewModifier {
    let isActive: Bool
    let rowsFallen: Int
    let triggerID: Int
    @State private var scaleY: CGFloat = 1.0

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 1.0, y: scaleY)
            .onChange(of: triggerID) { _, _ in
                guard isActive, rowsFallen > 0 else { return }
                scaleY = 1.14
                withAnimation(.spring(response: 0.36, dampingFraction: 0.65)) {
                    scaleY = 1.0
                }
            }
    }
}

// ============================================================================
// MARK: - Convenience extensions
// ============================================================================

extension View {
    func gravityDropPiece(isActive: Bool, rowsFallen: Int, cellStep: CGFloat, triggerID: Int) -> some View {
        modifier(GravityDropPieceModifier(isActive: isActive, rowsFallen: rowsFallen, cellStep: cellStep, triggerID: triggerID))
    }

    func gravityGlassStretch(isActive: Bool, rowsFallen: Int, triggerID: Int) -> some View {
        modifier(GravityGlassStretchModifier(isActive: isActive, rowsFallen: rowsFallen, triggerID: triggerID))
    }

    /// Win-cell celebration pulse + glow (#1)
    func winCelebration(isWinning: Bool, color: Color) -> some View {
        modifier(WinCelebrationModifier(isWinning: isWinning, color: color))
    }

    /// Score value pop-up on increment (#2)
    func scorePop(value: Int) -> some View {
        modifier(ScorePopModifier(value: value))
    }

    /// Bot-thinking cell pulse (#10)
    func botPulse(isActive: Bool) -> some View {
        modifier(BotPulseModifier(isActive: isActive))
    }
}
