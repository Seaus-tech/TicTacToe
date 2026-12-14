//
//  GameAnimations.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/11/26.
//


import SwiftUI

enum GameAnimations {
    // MARK: - 1. Gravity Drop Physics
    static func gravityFallSpring(rowsFallen: Int) -> Animation {
        let clampedRows = max(1, rowsFallen)
        let response = min(0.56, 0.24 + Double(clampedRows) * 0.045)
        return .spring(response: response, dampingFraction: 0.64, blendDuration: 0.08)
    }

    static let glassImpactSpring = Animation.spring(
        response: 0.26,
        dampingFraction: 0.48,
        blendDuration: 0.05
    )

    static let glassSettleSpring = Animation.spring(
        response: 0.38,
        dampingFraction: 0.68,
        blendDuration: 0.08
    )

    // MARK: - 2. Standard Piece Placement & Hover
    static let piecePlaceSpring = Animation.spring(
        response: 0.28,
        dampingFraction: 0.72
    )

    static let cellHoverEase = Animation.easeOut(duration: 0.14)

    static let botScanEase = Animation.easeInOut(duration: 0.14)

    // MARK: - 3. Win, Quantum Fade & Future Effects
    static let winCelebrateSpring = Animation.spring(
        response: 0.36,
        dampingFraction: 0.58
    )

    static let quantumFadeEase = Animation.easeInOut(duration: 0.28)
}

// MARK: - Gravity Drop Piece Fall Modifier

struct GravityDropPieceModifier: ViewModifier {
    let isActive: Bool
    let rowsFallen: Int
    let cellStep: CGFloat
    let triggerID: Int

    @State private var verticalOffset: CGFloat = 0
    @State private var fallStretchY: CGFloat = 1.0
    @State private var fallSquashX: CGFloat = 1.0

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: fallSquashX, y: fallStretchY, anchor: .bottom)
            .offset(y: verticalOffset)
            .onChange(of: triggerID) { _, newValue in
                guard isActive, newValue > 0 else { return }
                let dropRows = max(1, rowsFallen)
                verticalOffset = -CGFloat(dropRows) * cellStep
                fallStretchY = 1.24
                fallSquashX = 0.84

                withAnimation(GameAnimations.gravityFallSpring(rowsFallen: dropRows)) {
                    verticalOffset = 0
                    fallStretchY = 1.0
                    fallSquashX = 1.0
                }
            }
    }
}

// MARK: - Liquid Glass Tile Stretch-Down Modifier

struct GravityGlassStretchModifier: ViewModifier {
    let isActive: Bool
    let rowsFallen: Int
    let triggerID: Int

    @State private var stretchY: CGFloat = 1.0
    @State private var squashX: CGFloat = 1.0
    @State private var impactOffsetY: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: squashX, y: stretchY, anchor: .top)
            .offset(y: impactOffsetY)
            .task(id: triggerID) {
                guard isActive, triggerID > 0 else { return }
                let fallTravelSeconds = min(0.28, Double(max(1, rowsFallen)) * 0.035)
                try? await Task.sleep(for: .seconds(fallTravelSeconds))
                guard !Task.isCancelled else { return }

                // Liquid Glass stretches downward on impact
                withAnimation(GameAnimations.glassImpactSpring) {
                    stretchY = 1.18
                    squashX = 0.91
                    impactOffsetY = 3.5
                }

                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled else { return }

                // Elastic rebound back to sculpted glass resting shape
                withAnimation(GameAnimations.glassSettleSpring) {
                    stretchY = 1.0
                    squashX = 1.0
                    impactOffsetY = 0
                }
            }
    }
}

// MARK: - View Extensions

extension View {
    func gravityDropPiece(
        isActive: Bool,
        rowsFallen: Int,
        cellStep: CGFloat,
        triggerID: Int
    ) -> some View {
        modifier(
            GravityDropPieceModifier(
                isActive: isActive,
                rowsFallen: rowsFallen,
                cellStep: cellStep,
                triggerID: triggerID
            )
        )
    }

    func gravityGlassStretch(
        isActive: Bool,
        rowsFallen: Int,
        triggerID: Int
    ) -> some View {
        modifier(
            GravityGlassStretchModifier(
                isActive: isActive,
                rowsFallen: rowsFallen,
                triggerID: triggerID
            )
        )
    }
}
