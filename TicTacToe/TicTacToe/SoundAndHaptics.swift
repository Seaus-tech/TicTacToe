import Combine
//
//  SoundAndHaptics.swift
//  TicTacToe
//
//  Created by Yash Behera on 12/17/26.
//


import Foundation
import AVFoundation
import SwiftUI

#if os(iOS)
import UIKit
#elseif os(watchOS)
import WatchKit
#endif

@MainActor
final class SoundAndHaptics: ObservableObject {
    static let shared = SoundAndHaptics()

    @AppStorage("soundEffectsEnabled") var isSoundEnabled: Bool = true
    @AppStorage("hapticsEnabled") var isHapticsEnabled: Bool = true

    private var engine = AVAudioEngine()
    private var playerNode = AVAudioPlayerNode()
    private var isEngineReady = false

    private init() {
        setupAudioEngine()
    }

    private func setupAudioEngine() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)
        try? engine.start()
        isEngineReady = true
    }

    func playPiecePlaced(isX: Bool, isGravityDrop: Bool) {
        triggerHaptic(style: isGravityDrop ? .heavy : .medium)
        guard isSoundEnabled else { return }
        if isGravityDrop {
            playTone(frequency: 190, duration: 0.11, sweepTo: 110, volume: 0.35)
        } else {
            playTone(frequency: isX ? 540 : 660, duration: 0.075, sweepTo: isX ? 620 : 740, volume: 0.25)
        }
    }

    func playPowerUpTriggered() {
        triggerHaptic(style: .rigid)
        guard isSoundEnabled else { return }
        playTone(frequency: 420, duration: 0.18, sweepTo: 880, volume: 0.30)
    }

    func playWinFanfare() {
        triggerNotificationHaptic(.success)
        guard isSoundEnabled else { return }
        let notes: [Double] = [523.25, 659.25, 783.99, 1046.50]
        for (i, freq) in notes.enumerated() {
            Task {
                try? await Task.sleep(for: .milliseconds(i * 85))
                self.playTone(frequency: freq, duration: 0.16, sweepTo: freq * 1.02, volume: 0.28)
            }
        }
    }

    func playDrawTone() {
        triggerNotificationHaptic(.warning)
        guard isSoundEnabled else { return }
        playTone(frequency: 360, duration: 0.18, sweepTo: 310, volume: 0.22)
    }

    private func playTone(frequency: Double, duration: Double, sweepTo: Double, volume: Float) {
        if !engine.isRunning {
            try? engine.start()
        }
        guard isEngineReady, let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }
        let sampleRate = 44100.0
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData?[0] else { return }
        var phase: Double = 0
        for i in 0..<Int(frameCount) {
            let progress = Double(i) / Double(frameCount)
            let currentFreq = frequency + (sweepTo - frequency) * progress
            let envelope = Float(sin(Double.pi * progress)) * volume
            channelData[i] = Float(sin(phase)) * envelope
            phase += (2.0 * Double.pi * currentFreq) / sampleRate
        }

        playerNode.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if !playerNode.isPlaying {
            playerNode.play()
        }
    }

    private func triggerHaptic(style: HapticWeight) {
        guard isHapticsEnabled else { return }
        #if os(iOS)
        let generator: UIImpactFeedbackGenerator
        switch style {
        case .medium: generator = UIImpactFeedbackGenerator(style: .medium)
        case .heavy: generator = UIImpactFeedbackGenerator(style: .heavy)
        case .rigid: generator = UIImpactFeedbackGenerator(style: .rigid)
        }
        generator.impactOccurred()
        #elseif os(watchOS)
        WKInterfaceDevice.current().play(.click)
        #endif
    }

    private func triggerNotificationHaptic(_ type: NotificationHapticType) {
        guard isHapticsEnabled else { return }
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(type == .success ? .success : .warning)
        #elseif os(watchOS)
        WKInterfaceDevice.current().play(type == .success ? .success : .notification)
        #endif
    }

    private enum HapticWeight { case medium, heavy, rigid }
    private enum NotificationHapticType { case success, warning }
}
