//
//  EngineSettingsCard.swift
//  W820NBPowerOff
//

import SwiftUI

struct EngineSettingsCard: View {
    @ObservedObject var controller: AutoPowerOffController

    private var audio: SystemAudioMonitor { controller.audioMonitor }
    private var keepAlive: BackgroundKeepAliveManager { controller.keepAliveManager }

    var body: some View {
        StudioGlassCard(padding: 20, cornerRadius: 24) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Image(systemName: "cpu")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(AppTheme.indigoAccent)
                    Text("音频感知与 TrollStore 后台驻留")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.textPrimary)
                }

                // Live Audio Sensor Telemetry Matrix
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

                Divider()
                    .background(Color.white.opacity(0.08))

                // Policy Switches
                VStack(spacing: 14) {
                    SettingToggleRow(
                        icon: "airplayaudio",
                        iconColor: AppTheme.cyanAccent,
                        title: "仅当音频路由为蓝牙耳机时计时",
                        subtitle: "避免耳机未连接 iPad 音频时误触发自动关机",
                        isOn: $controller.requireBluetoothAudioRoute
                    )

                    SettingToggleRow(
                        icon: "bell.badge.fill",
                        iconColor: AppTheme.amberAccent,
                        title: "关机前 60 秒静音横幅提醒",
                        subtitle: "发送无声通知横幅（不触发系统音频流，不打断倒计时）",
                        isOn: $controller.enablePreShutdownNotification
                    )

                    SettingToggleRow(
                        icon: "checkmark.shield.fill",
                        iconColor: AppTheme.emeraldAccent,
                        title: "同步耳机内置定时兜底 (0xD1 / 0xD2)",
                        subtitle: "静音时同步写入耳机芯片硬件倒计时，iPad 断电或超出距离仍能关机",
                        isOn: $controller.enableHardwareTimerSync
                    )

                    SettingToggleRow(
                        icon: "location.fill",
                        iconColor: AppTheme.indigoAccent,
                        title: "超低功耗定位后台保活兜底",
                        subtitle: "3km 粗略定位锚点，完全不占用音频通道，重负载下防挂起",
                        isOn: $controller.enableLocationKeepAlive
                    )
                }
            }
        }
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
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(iconColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(AppTheme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: Binding(
                get: { isOn },
                set: { newVal in
                    AppTheme.lightImpact()
                    isOn = newVal
                }
            ))
            .labelsHidden()
            .toggleStyle(SwitchToggleStyle(tint: iconColor))
        }
    }
}
