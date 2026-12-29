//
//  NeoGridLiveActivityWidget.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/29/26.
//


import SwiftUI
import WidgetKit

#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.2, macOS 13.0, *)
struct NeoGridLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NeoGridMatchAttributes.self) { context in
            NeoGridLiveActivityBannerView(state: context.state)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.black))
                            .foregroundStyle(Color(red: 1.0, green: 0.22, blue: 0.37))
                        Text("\(context.state.scoreX)")
                            .font(.title3.weight(.heavy))
                            .monospacedDigit()
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 6) {
                        Text("\(context.state.scoreO)")
                            .font(.title3.weight(.heavy))
                            .monospacedDigit()
                        Image(systemName: "circle")
                            .font(.caption.weight(.black))
                            .foregroundStyle(Color(red: 0.04, green: 0.52, blue: 1.0))
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.state.statusText)
                            .font(.headline.weight(.bold))
                            .lineLimit(1)
                        Text("\(context.state.boardSummary) · vs \(context.state.opponentLabel)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if let deadline = context.state.turnDeadline, !context.state.isGameOver {
                        HStack(spacing: 6) {
                            Image(systemName: "timer")
                                .foregroundStyle(.orange)
                            Text("Blitz:")
                                .font(.caption2.weight(.semibold))
                            Text(timerInterval: Date.now...deadline, countsDown: true)
                                .font(.caption.weight(.heavy))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                        }
                    } else {
                        Text(context.state.isGameOver ? "Tap to start a rematch" : "Tap to return to match")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: context.state.currentToken == "X" ? "xmark" : "circle")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(
                            context.state.currentToken == "X"
                                ? Color(red: 1.0, green: 0.22, blue: 0.37)
                                : Color(red: 0.04, green: 0.52, blue: 1.0)
                        )
                    Text("\(context.state.scoreX)-\(context.state.scoreO)")
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                }
            } compactTrailing: {
                if let deadline = context.state.turnDeadline, !context.state.isGameOver {
                    Text(timerInterval: Date.now...deadline, countsDown: true)
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .frame(maxWidth: 42)
                } else {
                    Text(context.state.isGameOver ? "GG" : (context.state.isYourTurn ? "YOU" : "WAIT"))
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(context.state.isYourTurn ? .green : .secondary)
                }
            } minimal: {
                Image(systemName: context.state.currentToken == "X" ? "xmark" : "circle")
                    .font(.caption2.weight(.black))
                    .foregroundStyle(
                        context.state.currentToken == "X"
                            ? Color(red: 1.0, green: 0.22, blue: 0.37)
                            : Color(red: 0.04, green: 0.52, blue: 1.0)
                    )
            }
            .widgetURL(URL(string: "neogrid://play"))
            .keylineTint(
                context.state.currentToken == "X"
                    ? Color(red: 1.0, green: 0.22, blue: 0.37)
                    : Color(red: 0.04, green: 0.52, blue: 1.0)
            )
        }
    }
}

@available(iOS 16.2, macOS 13.0, *)
private struct NeoGridLiveActivityBannerView: View {
    let state: NeoGridMatchAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("NEO-GRID")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.secondary)
                    Text("• \(state.boardSummary)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(state.statusText)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let deadline = state.turnDeadline, !state.isGameOver {
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                        Text(timerInterval: Date.now...deadline, countsDown: true)
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    }
                } else {
                    Text("vs \(state.opponentLabel)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 10) {
                VStack(spacing: 2) {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(Color(red: 1.0, green: 0.22, blue: 0.37))
                    Text("\(state.scoreX)")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                }

                Text(":")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.secondary)

                VStack(spacing: 2) {
                    Image(systemName: "circle")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(Color(red: 0.04, green: 0.52, blue: 1.0))
                    Text("\(state.scoreO)")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                }
            }
        }
    }
}
#endif
