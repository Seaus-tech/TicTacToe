import SwiftUI

typealias AppAnimations = GameAnimations

enum GameAnimations {
    static let piecePlaceSpring = Animation.spring(response: 0.34, dampingFraction: 0.72)
    static let cellHoverEase = Animation.easeOut(duration: 0.14)
    static let botScanEase = Animation.easeInOut(duration: 0.16)
    static let coinFlipSpring = Animation.spring(response: 0.75, dampingFraction: 0.62)
    static let coinRevealSpring = Animation.spring(response: 0.45, dampingFraction: 0.72)
}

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
                withAnimation(.interpolatingSpring(stiffness: 260, damping: 18)) {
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
    @State private var scaleX: CGFloat = 1.0

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: scaleX, y: scaleY)
            .onChange(of: triggerID) { _, _ in
                guard isActive, rowsFallen > 0 else { return }
                scaleX = 1.12
                scaleY = 0.86
                withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) {
                    scaleX = 1.0
                    scaleY = 1.0
                }
            }
    }
}

extension View {
    func gravityDropPiece(isActive: Bool, rowsFallen: Int, cellStep: CGFloat, triggerID: Int) -> some View {
        modifier(GravityDropPieceModifier(isActive: isActive, rowsFallen: rowsFallen, cellStep: cellStep, triggerID: triggerID))
    }

    func gravityGlassStretch(isActive: Bool, rowsFallen: Int, triggerID: Int) -> some View {
        modifier(GravityGlassStretchModifier(isActive: isActive, rowsFallen: rowsFallen, triggerID: triggerID))
    }
}
