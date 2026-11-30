//
//  EngineSettingsCard.swift
//  W820NBPowerOff
//

import SwiftUI

struct EngineSettingsCard: View {
    @ObservedObject var controller: AutoPowerOffController
    var isCompact: Bool = false

    private var audio: SystemAudioMonitor { controller.audioMonitor }
    private var keepAlive: BackgroundKeepAliveManager { controller.keepAliveManager }

    var body: some View {
        StudioGlassCard(padding: isCompact ? 16 : 20, cornerRadius: isCompact ? 20 : 24) {
            VStack(alignment: .leading, spacing: isCompact ? 14 : 18) {
                HStack(spacing: 8) {
                    Image(systemName: "cpu")
                        .font(.system(size: isCompact ? 15 : 16, weight: .bold))
                        .foregroundColor(AppTheme.indigoAccent)
                    Text("音频感知与 TrollStore 驻留")
                        .font(.system(size: isCompact ? 15.5 : 17, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                // Live Audio Sensor Telemetry Matrix (adapts cleanly for 320pt Slide Over)
                if isCompact {
                    VStack(spacing: 8) {
                        CompactSensorRow(
                            title: "AVAudioSession",
                            value: audio.avSessionOtherAudioPlaying ? "混音活跃" : "静音空闲",
                            isActive: audio.avSessionOtherAudioPlaying
                        )
                        CompactSensorRow(
                            title: "MediaRemote",
                            value: audio.mediaRemoteIsPlaying ? "正在播放" : "未播放",
                            isActive: audio.mediaRemoteIsPlaying
                        )
                        CompactSensorRow(
                            title: "后台驻留引擎",
                            value: keepAlive.isAssertionActive ? "无限断言已获批" : "BLE 中心守护",
                            isActive: keepAlive.isAssertionActive || controller.isAutoPowerOffEnabled
                        )
                    }
                } else {
                    HStack(spacing: 10) {
                        SensorTelemetryTile(
                            title: "AVAudioSession",
                            value: audio.avSessionOtherAudioPlaying ? "混音活跃" : "静音空闲",
                            isActive: audio.avSessionOtherAudioPlaying
                        )
                        SensorTelemetryTile(
                            title: "MediaRemote",
                            value: audio.mediaRemoteIsPlaying ? "正在播放" : "未播放",
                            isActive: audio.mediaRemoteIsPlaying
                        )
                        SensorTelemetryTile(
                            title: "后台驻留引擎",
                            value: keepAlive.isAssertionActive ? "无限断言已获批" : "BLE 中心守护",
                            isActive: keepAlive.isAssertionActive || controller.isAutoPowerOffEnabled
                        )
                    }
                }

                Divider()
                    .background(Color.white.opacity(0.08))

                // Policy Switches
                VStack(spacing: isCompact ? 12 : 14) {
                    SettingToggleRow(
                        icon: "airplayaudio",
                        iconColor: AppTheme.cyanAccent,
                        title: "仅当路由为蓝牙耳机时计时",
                        subtitle: "避免耳机未连接 iPad 音频时误触发自动关机",
                        isCompact: isCompact,
                        isOn: $controller.requireBluetoothAudioRoute
                    )

                    SettingToggleRow(
                        icon: "bell.badge.fill",
                        iconColor: AppTheme.amberAccent,
                        title: "关机前 60 秒静音横幅提醒",
                        subtitle: "发送无声通知横幅，不触发音频流、不打断倒计时",
                        isCompact: isCompact,
                        isOn: $controller.enablePreShutdownNotification
                    )

                    SettingToggleRow(
                        icon: "checkmark.shield.fill",
                        iconColor: AppTheme.emeraldAccent,
                        title: "同步耳机硬件定时兜底 (0xD1)",
                        subtitle: "静音时写入耳机芯片倒计时，iPad 断电或超距仍能关机",
                        isCompact: isCompact,
                        isOn: $controller.enableHardwareTimerSync
                    )

                    SettingToggleRow(
                        icon: "location.fill",
                        iconColor: AppTheme.indigoAccent,
                        title: "超低功耗定位后台保活兜底",
                        subtitle: "3km 粗略定位锚点，不占音频通道，重负载防挂起",
                        isCompact: isCompact,
                        isOn: $controller.enableLocationKeepAlive
                    )
                }
            }
        }
    }
}

private struct CompactSensorRow: View {
    let title: String
    let value: String
    let isActive: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(isActive ? AppTheme.emeraldAccent : AppTheme.textMuted)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(AppTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(isActive ? AppTheme.emeraldAccent : AppTheme.textMuted)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    isActive ? AppTheme.emeraldAccent.opacity(0.28) : AppTheme.cardBorder,
                    lineWidth: 1
                )
        )
    }
}

private struct SensorTelemetryTile: View {
    let title: String
    let value: String
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Circle()
                    .fill(isActive ? AppTheme.emeraldAccent : AppTheme.textMuted)
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(AppTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(isActive ? AppTheme.textPrimary : AppTheme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(
                    isActive ? AppTheme.emeraldAccent.opacity(0.28) : AppTheme.cardBorder,
                    lineWidth: 1
                )
        )
    }
}

private struct SettingToggleRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    var isCompact: Bool = false
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: isCompact ? 10 : 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: isCompact ? 32 : 36, height: isCompact ? 32 : 36)
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 13.5 : 15, weight: .semibold))
                    .foregroundColor(iconColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: isCompact ? 13 : 14, weight: .semibold, design: .rounded))
                    .foregroundColor(AppTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("", isOn: Binding(
                get: { isOn },
                set: { newVal in
                    AppTheme.lightImpact()
                    isOn = newVal
                }
            ))
            .labelsHidden()
            .toggleStyle(SwitchToggleStyle(tint: iconColor))
            .fixedSize()
        }
    }
}
