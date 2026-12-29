//
//  PieceSkin.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/17/26.
//


import SwiftUI

enum PieceSkin: String, CaseIterable, Identifiable {
    case classic = "Classic X & O"
    case flameAndIce = "Flame & Ice"
    case sunAndMoon = "Sun & Moon"
    case crownAndBolt = "Crown & Bolt"
    case starAndHeart = "Star & Heart"

    var id: String { rawValue }


    var xSymbol: String {
        switch self {
        case .classic: return "xmark"
        case .flameAndIce: return "flame.fill"
        case .sunAndMoon: return "sun.max.fill"
        case .crownAndBolt: return "crown.fill"
        case .starAndHeart: return "star.fill"
        }
    }

    var oSymbol: String {
        switch self {
        case .classic: return "circle"
        case .flameAndIce: return "snowflake"
        case .sunAndMoon: return "moon.stars.fill"
        case .crownAndBolt: return "bolt.fill"
        case .starAndHeart: return "heart.fill"
        }
    }

    func symbol(for token: String) -> String {
        token == "X" ? xSymbol : oSymbol
    }
}

enum NeonPalette: String, CaseIterable, Identifiable {
    case crimsonCobalt = "Red & Blue"
    case cyberpunk = "Pink & Light Blue"
    case emeraldGold = "Green & Gold"
    case ultravioletMint = "Purple & Mint"

    var id: String { rawValue }

    init(fromStoredRaw raw: String) {
        if let exact = NeonPalette(rawValue: raw) {
            self = exact
            return
        }
        switch raw {
        case "Cyber Magenta & Cyan": self = .cyberpunk
        case "Emerald & Solar Gold": self = .emeraldGold
        case "Ultraviolet & Mint":   self = .ultravioletMint
        default:                     self = .crimsonCobalt
        }
    }

    var xColor: Color {
        switch self {
        case .crimsonCobalt: return Color(red: 1.0, green: 0.22, blue: 0.37)
        case .cyberpunk: return Color(red: 1.0, green: 0.16, blue: 0.72)
        case .emeraldGold: return Color(red: 1.0, green: 0.76, blue: 0.12)
        case .ultravioletMint: return Color(red: 0.68, green: 0.32, blue: 1.0)
        }
    }

    var oColor: Color {
        switch self {
        case .crimsonCobalt: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .cyberpunk: return Color(red: 0.0, green: 0.90, blue: 0.95)
        case .emeraldGold: return Color(red: 0.18, green: 0.85, blue: 0.48)
        case .ultravioletMint: return Color(red: 0.15, green: 0.92, blue: 0.68)
        }
    }
}

struct LaserVictoryBeam: View {
    let winningLine: [Int]
    let dimension: Int
    let trayPadding: CGFloat
    let gridSpacing: CGFloat
    let color: Color

    @State private var trimEnd: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            if let first = winningLine.first, let last = winningLine.last, dimension > 0 {
                let side = min(proxy.size.width, proxy.size.height)
                let cellSide = (side - trayPadding * 2 - gridSpacing * CGFloat(dimension - 1)) / CGFloat(dimension)

                let start = centerPoint(for: first, dimension: dimension, cellSide: cellSide)
                let end = centerPoint(for: last, dimension: dimension, cellSide: cellSide)

                Path { path in
                    path.move(to: start)
                    path.addLine(to: end)
                }
                .trim(from: 0, to: trimEnd)
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: max(5, cellSide * 0.14), lineCap: .round)
                )
                .shadow(color: color.opacity(0.9), radius: 12)
                .shadow(color: .white.opacity(0.8), radius: 3)
                .onAppear {
                    trimEnd = 0
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                        trimEnd = 1.0
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func centerPoint(for index: Int, dimension: Int, cellSide: CGFloat) -> CGPoint {
        let row = CGFloat(index / dimension)
        let col = CGFloat(index % dimension)
        let x = trayPadding + col * (cellSide + gridSpacing) + cellSide * 0.5
        let y = trayPadding + row * (cellSide + gridSpacing) + cellSide * 0.5
        return CGPoint(x: x, y: y)
    }
}
