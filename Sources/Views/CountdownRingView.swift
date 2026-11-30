//
//  CountdownRingView.swift
//  W820NBPowerOff
//

import SwiftUI

struct CountdownRingView: View {
    @ObservedObject var controller: AutoPowerOffController
    @State private var pulseAnimation = false
    @State private var showImmediatePowerOffConfirm = false

    private var colors: (Color, Color) {
        AppTheme.phaseColors(for: controller.phase, remainingSeconds: controller.remainingSeconds)
    }

    var body: some View {
        StudioGlassCard(padding: 24, cornerRadius: 28, highlightColor: colors.0) {
            VStack(spacing: 22) {
                // Header Row: Auto Power-Off Master Switch
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("无音频自动关机守护")
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)
                        Text(phaseSubtitle)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { controller.isAutoPowerOffEnabled },
                        set: { newValue in
                            AppTheme.lightImpact()
                            controller.isAutoPowerOffEnabled = newValue
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: colors.0))
                }

                // Precision Circular Dial
                ZStack {
                    // Ambient radial glow
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [colors.0.opacity(pulseAnimation ? 0.22 : 0.10), Color.clear],
                                center: .center,
                                startRadius: 20,
                                endRadius: 135
                            )
                        )
                        .frame(width: 260, height: 260)

                    // Subtle tick marks ring
                    ForEach(0..<36, id: \.self) { idx in
                        Rectangle()
                            .fill(Color.white.opacity(idx % 3 == 0 ? 0.16 : 0.06))
                            .frame(width: idx % 3 == 0 ? 2 : 1, height: idx % 3 == 0 ? 9 : 5)
                            .offset(y: -112)
                            .rotationEffect(.degrees(Double(idx) * 10))
                    }

                    // Track Circle
                    Circle()
                        .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .frame(width: 204, height: 204)

                    // Active Progress Arc
                    Circle()
                        .trim(from: 0, to: CGFloat(controller.countdownProgress))
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(colors: [colors.1, colors.0, colors.1]),
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .frame(width: 204, height: 204)
                        .rotationEffect(.degrees(-90))
                        .shadow(color: colors.0.opacity(0.45), radius: 10, x: 0, y: 0)
                        .animation(.easeInOut(duration: 0.45), value: controller.countdownProgress)

                    // Center Readout
                    VStack(spacing: 6) {
                        StatusPillBadge(
                            icon: phaseIcon,
                            text: phaseBadgeTitle,
                            color: colors.0
                        )

                        Text(centerPrimaryText)
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)

                        if let fireTime = controller.estimatedShutdownTimeText {
                            Text("预计 \(fireTime) 关机")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(colors.0.opacity(0.95))
                        } else if let mediaInfo = controller.audioMonitor.nowPlayingSummary {
                            Text(mediaInfo)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(AppTheme.emeraldAccent)
                                .lineLimit(1)
                                .frame(maxWidth: 156)
                        } else {
                            Text("设定阈值 \(controller.timeoutMinutes) 分钟")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(AppTheme.textMuted)
                        }
                    }
                }
                .padding(.vertical, 4)

                // Quick Action Bar
                HStack(spacing: 12) {
                    Button {
                        AppTheme.lightImpact()
                        controller.resetIdleTimerManually()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .semibold))
                            Text("重置计时")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                        }
                        .foregroundColor(AppTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(AppTheme.cardElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .opacity(controller.phase == .countingDown ? 1.0 : 0.5)
                    .disabled(controller.phase != .countingDown)

                    Button {
                        AppTheme.warningHaptic()
                        showImmediatePowerOffConfirm = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "power")
                                .font(.system(size: 14, weight: .bold))
                            Text("立即关机")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [AppTheme.coralAccent, Color(red: 0.85, green: 0.22, blue: 0.36)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                        .shadow(color: AppTheme.coralAccent.opacity(0.32), radius: 8, x: 0, y: 4)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .alert(isPresented: $showImmediatePowerOffConfirm) {
                        Alert(
                            title: Text("立即关闭漫步者耳机？"),
                            message: Text("将通过 BLE 发送 0xCE 关机指令（AA 01 CE 21 92），耳机电源将立即关闭。"),
                            primaryButton: .destructive(Text("立即关机")) {
                                controller.triggerImmediatePowerOff()
                            },
                            secondaryButton: .cancel(Text("取消"))
                        )
                    }
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                pulseAnimation = true
            }
        }
    }

    private var centerPrimaryText: String {
        switch controller.phase {
        case .sendingPowerOff:
            return "关机中"
        case .poweredOffSuccess:
            return "已关机"
        default:
            return controller.formattedCountdown
        }
    }

    private var phaseBadgeTitle: String {
        switch controller.phase {
        case .disabled: return "守护已暂停"
        case .waitingForHeadphones: return "等待耳机就绪"
        case .audioPlaying: return "音频播放中"
        case .countingDown: return "静音倒计时"
        case .sendingPowerOff: return "发送 0xCE"
        case .poweredOffSuccess: return "已自动关机"
        }
    }

    private var phaseIcon: String {
        switch controller.phase {
        case .disabled: return "pause.circle.fill"
        case .waitingForHeadphones: return "dot.radiowaves.left.and.right"
        case .audioPlaying: return "waveform"
        case .countingDown: return "timer"
        case .sendingPowerOff: return "power"
        case .poweredOffSuccess: return "checkmark.circle.fill"
        }
    }

    private var phaseSubtitle: String {
        switch controller.phase {
        case .disabled:
            return "开启开关后，无音频输出达设定时长将自动关闭耳机"
        case .waitingForHeadphones:
            return controller.requireBluetoothAudioRoute
                ? "请连接漫步者 W820NB 蓝牙音频与 BLE 控制通道"
                : "等待与漫步者 W820NB 建立 BLE 控制连接"
        case .audioPlaying:
            return "检测到 iPad 正在输出音频，倒计时挂起并保持满额重置"
        case .countingDown:
            return "当前无音频输出，若恢复播放将立即重置计时"
        case .sendingPowerOff:
            return "正在向漫步者耳机下发 BLE 硬件关机数据包..."
        case .poweredOffSuccess:
            return "关机指令已送达，下次耳机开机连接后将自动恢复守护"
        }
    }
}
