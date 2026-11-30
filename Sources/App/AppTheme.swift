//
//  AppTheme.swift
//  W820NBPowerOff
//

import SwiftUI
import UIKit

enum AppTheme {
    // Deep acoustic studio palette
    static let canvasTop = Color(red: 0.043, green: 0.059, blue: 0.106)     // #0B0F1B
    static let canvasBottom = Color(red: 0.071, green: 0.094, blue: 0.161)  // #121829
    static let cardSurface = Color(red: 0.102, green: 0.133, blue: 0.216).opacity(0.78)
    static let cardElevated = Color(red: 0.137, green: 0.176, blue: 0.278).opacity(0.65)
    static let cardBorder = Color.white.opacity(0.09)
    static let cardHighlightBorder = Color.white.opacity(0.16)

    // Semantic accents
    static let cyanAccent = Color(red: 0.086, green: 0.780, blue: 0.898)    // #16C7E5
    static let indigoAccent = Color(red: 0.400, green: 0.447, blue: 0.988)  // #6672FC
    static let emeraldAccent = Color(red: 0.098, green: 0.824, blue: 0.592) // #19D297
    static let amberAccent = Color(red: 0.976, green: 0.686, blue: 0.196)   // #F9AF32
    static let coralAccent = Color(red: 0.969, green: 0.345, blue: 0.443)   // #F75871

    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.635, green: 0.690, blue: 0.796)
    static let textMuted = Color(red: 0.435, green: 0.490, blue: 0.600)

    static func phaseColors(for phase: AutoPowerOffController.MonitorPhase, remainingSeconds: Int) -> (Color, Color) {
        switch phase {
        case .disabled:
            return (Color(white: 0.42), Color(white: 0.28))
        case .waitingForHeadphones:
            return (indigoAccent, cyanAccent.opacity(0.75))
        case .audioPlaying:
            return (emeraldAccent, cyanAccent)
        case .countingDown:
            if remainingSeconds <= 60 {
                return (coralAccent, amberAccent)
            }
            return (cyanAccent, indigoAccent)
        case .sendingPowerOff:
            return (coralAccent, amberAccent)
        case .poweredOffSuccess:
            return (emeraldAccent, indigoAccent)
        }
    }

    static func lightImpact() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred()
    }

    static func mediumImpact() {
        let gen = UIImpactFeedbackGenerator(style: .medium)
        gen.impactOccurred()
    }

    static func warningHaptic() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.warning)
    }
}

struct StudioGlassCard<Content: View>: View {
    var padding: CGFloat = 20
    var cornerRadius: CGFloat = 24
    var highlightColor: Color? = nil
    let content: Content

    init(
        padding: CGFloat = 20,
        cornerRadius: CGFloat = 24,
        highlightColor: Color? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.highlightColor = highlightColor
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(AppTheme.cardSurface)
                    if let glow = highlightColor {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [glow.opacity(0.14), Color.clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                highlightColor?.opacity(0.42) ?? AppTheme.cardHighlightBorder,
                                AppTheme.cardBorder
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

struct StatusPillBadge: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundColor(color)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(color.opacity(0.32), lineWidth: 1)
        )
    }
}
