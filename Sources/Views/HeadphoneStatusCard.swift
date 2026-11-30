//
//  HeadphoneStatusCard.swift
//  W820NBPowerOff
//

import SwiftUI

struct HeadphoneStatusCard: View {
    @ObservedObject var controller: AutoPowerOffController
    let onOpenScanner: () -> Void

    private var ble: EdifierBLEManager { controller.bleManager }
    private var audio: SystemAudioMonitor { controller.audioMonitor }

    var body: some View {
        StudioGlassCard(
            padding: 20,
            cornerRadius: 24,
            highlightColor: ble.connectionState.isConnected ? AppTheme.cyanAccent : nil
        ) {
            VStack(alignment: .leading, spacing: 18) {
                // Top Device Header
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: ble.connectionState.isConnected
                                        ? [AppTheme.cyanAccent.opacity(0.28), AppTheme.indigoAccent.opacity(0.22)]
                                        : [Color.white.opacity(0.08), Color.white.opacity(0.04)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 54, height: 54)

                        Image(systemName: "headphones")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundColor(ble.connectionState.isConnected ? AppTheme.cyanAccent : AppTheme.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(displayModelTitle)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundColor(AppTheme.textPrimary)
                                .lineLimit(1)

                            if let fw = ble.firmwareVersion {
                                Text("v\(fw)")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(AppTheme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                            }
                        }

                        Text(ble.connectionState.statusText)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(ble.connectionState.isConnected ? AppTheme.emeraldAccent : AppTheme.amberAccent)
                    }

                    Spacer()

                    Button {
                        AppTheme.lightImpact()
                        onOpenScanner()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: ble.connectionState.isConnected ? "antenna.radiowaves.left.and.right" : "magnifyingglass")
                                .font(.system(size: 12, weight: .semibold))
                            Text(ble.connectionState.isConnected ? "设备/指令" : "配对连接")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                        }
                        .foregroundColor(AppTheme.cyanAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.cyanAccent.opacity(0.14))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(AppTheme.cyanAccent.opacity(0.35), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }

                // Telemetry Pills Row: Battery + Audio Route + MAC
                HStack(spacing: 10) {
                    BatteryPillView(percent: ble.batteryPercent)

                    HStack(spacing: 6) {
                        Image(systemName: audio.isBluetoothAudioRouted ? "airplayaudio" : "speaker.wave.2.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(audio.isEdifierAudioRouted ? AppTheme.emeraldAccent : AppTheme.textSecondary)
                        Text("路由: \(audio.activeOutputPortName)")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )

                    Spacer(minLength: 0)

                    if ble.connectionState.isConnected {
                        Button {
                            AppTheme.lightImpact()
                            ble.refreshAllDeviceStates()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(AppTheme.textSecondary)
                                .padding(8)
                                .background(Circle().fill(Color.white.opacity(0.07)))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }

                // Quick Edifier Acoustic Mode Switcher (ANC / Ambient / Normal + Game Mode)
                if ble.connectionState.isConnected {
                    Divider()
                        .background(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("声学快捷控制 (mEDIFIER 协议)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(AppTheme.textSecondary)
                            Spacer()
                            Button {
                                AppTheme.lightImpact()
                                ble.setGameMode(!ble.isGameModeOn)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "gamecontroller.fill")
                                        .font(.system(size: 11))
                                    Text(ble.isGameModeOn ? "游戏模式: 开" : "游戏模式: 关")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                }
                                .foregroundColor(ble.isGameModeOn ? AppTheme.amberAccent : AppTheme.textSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(ble.isGameModeOn ? AppTheme.amberAccent.opacity(0.16) : Color.white.opacity(0.06))
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }

                        HStack(spacing: 8) {
                            ForEach(EdifierNoiseMode.allCases) { mode in
                                let selected = (ble.noiseMode == mode)
                                Button {
                                    AppTheme.lightImpact()
                                    ble.setNoiseMode(mode)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: mode.iconName)
                                            .font(.system(size: 12, weight: .semibold))
                                        Text(mode.title)
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    }
                                    .foregroundColor(selected ? .white : AppTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(
                                                selected
                                                    ? LinearGradient(
                                                        colors: [AppTheme.cyanAccent.opacity(0.85), AppTheme.indigoAccent.opacity(0.85)],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                    : LinearGradient(
                                                        colors: [Color.white.opacity(0.05), Color.white.opacity(0.05)],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                            )
                                    )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(AppTheme.amberAccent)
                        Text("首次使用请先在系统蓝牙连接 W820NB 音频，再点击右上角「配对连接」绑定名为 EDIFIER BLE 的控制通道。")
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(AppTheme.amberAccent.opacity(0.09))
                    )
                }
            }
        }
    }

    private var displayModelTitle: String {
        if let custom = ble.headphoneCustomName, !custom.isEmpty {
            return custom
        }
        if ble.connectionState.isConnected {
            return ble.detectedModel.displayName
        }
        if let saved = ble.savedPeripheralName, !saved.isEmpty {
            return saved
        }
        return "EDIFIER W820NB"
    }
}

private struct BatteryPillView: View {
    let percent: Int?

    private var tintColor: Color {
        guard let pct = percent else { return AppTheme.textMuted }
        if pct <= 20 { return AppTheme.coralAccent }
        if pct <= 45 { return AppTheme.amberAccent }
        return AppTheme.emeraldAccent
    }

    var body: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(tintColor.opacity(0.85), lineWidth: 1.2)
                    .frame(width: 20, height: 10)

                if let pct = percent {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(tintColor)
                        .frame(width: max(2, CGFloat(pct) / 100.0 * 16.0), height: 6)
                        .padding(.leading, 2)
                }
            }

            Text(percent != nil ? "\(percent!)%" : "--%")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(percent != nil ? tintColor : AppTheme.textMuted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tintColor.opacity(0.12))
        )
    }
}
