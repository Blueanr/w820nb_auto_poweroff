//
//  DeviceScannerSheet.swift
//  W820NBPowerOff
//

import SwiftUI

struct DeviceScannerSheet: View {
    @Environment(\.presentationMode) private var presentationMode
    @ObservedObject var controller: AutoPowerOffController

    @State private var showAllBLEDevices = false
    @State private var customHexCommand = "D0"
    @State private var sendAsRawFrame = false
    @State private var selectedTab = 0

    private var ble: EdifierBLEManager { controller.bleManager }

    var body: some View {
        NavigationView {
            ZStack {
                LinearGradient(
                    colors: [AppTheme.canvasTop, AppTheme.canvasBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 16) {
                    Picker("功能页", selection: $selectedTab) {
                        Text("BLE 耳机配对").tag(0)
                        Text("mEDIFIER 终端").tag(1)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    if selectedTab == 0 {
                        scannerPanel
                    } else {
                        protocolConsolePanel
                    }
                }
            }
            .navigationBarTitle("漫步者 W820NB 连接与调试", displayMode: .inline)
            .navigationBarItems(
                leading: Button(ble.connectionState == .scanning ? "停止扫描" : "重新扫描") {
                    if ble.connectionState == .scanning {
                        ble.stopScan()
                    } else {
                        ble.startScan(includeAllDevices: showAllBLEDevices, duration: 15)
                    }
                },
                trailing: Button("完成") {
                    ble.stopScan()
                    presentationMode.wrappedValue.dismiss()
                }
            )
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .preferredColorScheme(.dark)
        .onAppear {
            if !ble.connectionState.isConnected {
                ble.startScan(includeAllDevices: showAllBLEDevices, duration: 15)
            }
        }
    }

    private var scannerPanel: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Current Connection Card
                StudioGlassCard(padding: 18, cornerRadius: 20, highlightColor: ble.connectionState.isConnected ? AppTheme.emeraldAccent : nil) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("当前控制通道状态")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(AppTheme.textSecondary)
                                Text(ble.connectionState.statusText)
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .foregroundColor(ble.connectionState.isConnected ? AppTheme.emeraldAccent : AppTheme.amberAccent)
                            }
                            Spacer()
                            if ble.connectionState.isConnected {
                                Button {
                                    AppTheme.lightImpact()
                                    ble.disconnectCurrentDevice(clearSavedBinding: false)
                                } label: {
                                    Text("断开 BLE")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(AppTheme.coralAccent)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(AppTheme.coralAccent.opacity(0.14)))
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }

                        if let mac = ble.classicMACAddress {
                            Text("经典蓝牙音频 MAC: \(mac)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(AppTheme.textSecondary)
                        }

                        HStack {
                            Toggle("耳机开机自动重连 BLE", isOn: Binding(
                                get: { ble.autoConnectEnabled },
                                set: { ble.autoConnectEnabled = $0 }
                            ))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(AppTheme.textPrimary)
                                .toggleStyle(SwitchToggleStyle(tint: AppTheme.cyanAccent))
                        }

                        if ble.savedPeripheralUUID != nil {
                            Button {
                                AppTheme.lightImpact()
                                ble.disconnectCurrentDevice(clearSavedBinding: true)
                            } label: {
                                Text("清除已记忆的耳机 UUID 绑定")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(AppTheme.textMuted)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }

                // Filter Toggle
                HStack(spacing: 8) {
                    Text("附近 BLE 设备 (\(ble.discoveredDevices.count))")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    Toggle("显示全部", isOn: Binding(
                        get: { showAllBLEDevices },
                        set: { val in
                            showAllBLEDevices = val
                            ble.startScan(includeAllDevices: val, duration: 15)
                        }
                    ))
                    .font(.system(size: 12))
                    .foregroundColor(AppTheme.textSecondary)
                    .toggleStyle(SwitchToggleStyle(tint: AppTheme.indigoAccent))
                    .fixedSize()
                }

                if ble.discoveredDevices.isEmpty {
                    StudioGlassCard(padding: 24, cornerRadius: 20) {
                        VStack(spacing: 10) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 28))
                                .foregroundColor(AppTheme.cyanAccent)
                            Text("正在搜索 EDIFIER BLE / W820NB...")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(AppTheme.textPrimary)
                            Text("请确保耳机处于开机状态，且当前未被手机端 Edifier Connect App 独占连接。若曾修改过耳机名称，可开启上方「显示非漫步者设备」。")
                                .font(.system(size: 12))
                                .foregroundColor(AppTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ForEach(ble.discoveredDevices) { item in
                        Button {
                            AppTheme.mediumImpact()
                            ble.connect(deviceID: item.id)
                        } label: {
                            StudioGlassCard(
                                padding: 15,
                                cornerRadius: 18,
                                highlightColor: item.isEdifierCandidate ? AppTheme.cyanAccent : nil
                            ) {
                                HStack(spacing: 12) {
                                    Image(systemName: item.isEdifierCandidate ? "headphones.circle.fill" : "wave.3.right.circle.fill")
                                        .font(.system(size: 26))
                                        .foregroundColor(item.isEdifierCandidate ? AppTheme.cyanAccent : AppTheme.textMuted)

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(item.name)
                                                .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                                .foregroundColor(AppTheme.textPrimary)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)
                                            if item.isEdifierCandidate {
                                                Text("漫步者")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundColor(AppTheme.emeraldAccent)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Capsule().fill(AppTheme.emeraldAccent.opacity(0.15)))
                                                    .fixedSize()
                                            }
                                        }
                                        Text("RSSI \(item.rssi) dBm · \(item.id.uuidString.prefix(8))...")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(AppTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Text("连接")
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule().fill(
                                                LinearGradient(
                                                    colors: [AppTheme.cyanAccent, AppTheme.indigoAccent],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                        )
                                        .fixedSize()
                                }
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .padding(16)
        }
    }

    private var protocolConsolePanel: some View {
        VStack(spacing: 14) {
            StudioGlassCard(padding: 16, cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("发送十六进制指令（自动追加 0xAA 包头与 0x2019 校验和）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AppTheme.textSecondary)

                    HStack(spacing: 10) {
                        TextField("例如 CE (关机) / D0 (电量)", text: $customHexCommand)
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .foregroundColor(AppTheme.textPrimary)
                            .autocapitalization(.allCharacters)
                            .disableAutocorrection(true)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.white.opacity(0.07))
                            )

                        Button {
                            AppTheme.lightImpact()
                            _ = ble.sendCustomHex(customHexCommand, rawPacket: sendAsRawFrame)
                        } label: {
                            Text("发送")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppTheme.cyanAccent)
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    HStack(spacing: 8) {
                        Toggle("原始帧直发", isOn: $sendAsRawFrame)
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.textSecondary)
                            .toggleStyle(SwitchToggleStyle(tint: AppTheme.amberAccent))

                        Spacer()

                        Button("清空日志") {
                            ble.clearLogs()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AppTheme.coralAccent)
                        .fixedSize()
                    }
                }
            }
            .padding(.horizontal, 20)

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(ble.packetLogs) { log in
                        HStack(alignment: .top, spacing: 8) {
                            Text(log.direction.rawValue)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(colorForDirection(log.direction))
                                .frame(width: 30)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(colorForDirection(log.direction).opacity(0.15))
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Self.timeFormatter.string(from: log.timestamp)) · \(log.summary)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(AppTheme.textPrimary)
                                if !log.hexPayload.isEmpty {
                                    Text(log.hexPayload)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(AppTheme.textSecondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(0.04))
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    private func colorForDirection(_ dir: PacketLogItem.Direction) -> Color {
        switch dir {
        case .tx: return AppTheme.cyanAccent
        case .rx: return AppTheme.emeraldAccent
        case .info: return AppTheme.amberAccent
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}
