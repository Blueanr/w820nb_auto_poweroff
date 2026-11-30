//
//  MainDashboardView.swift
//  W820NBPowerOff
//

import SwiftUI

struct MainDashboardView: View {
    @ObservedObject var controller: AutoPowerOffController
    @State private var showScannerSheet = false

    var body: some View {
        GeometryReader { proxy in
            let isWideLayout = proxy.size.width >= 740

            ZStack {
                // Deep Obsidian Studio Ambient Background
                LinearGradient(
                    colors: [AppTheme.canvasTop, AppTheme.canvasBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                // Ambient Corner Aurora Glows
                Circle()
                    .fill(AppTheme.cyanAccent.opacity(0.09))
                    .frame(width: 440, height: 440)
                    .blur(radius: 90)
                    .offset(x: -proxy.size.width * 0.32, y: -proxy.size.height * 0.28)
                    .allowsHitTesting(false)

                Circle()
                    .fill(AppTheme.indigoAccent.opacity(0.10))
                    .frame(width: 480, height: 480)
                    .blur(radius: 100)
                    .offset(x: proxy.size.width * 0.32, y: proxy.size.height * 0.25)
                    .allowsHitTesting(false)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        topNavigationHeader

                        if isWideLayout {
                            // Optimized Two-Column Studio Layout for iPad Pro 11" (Landscape & Portrait)
                            HStack(alignment: .top, spacing: 22) {
                                VStack(spacing: 22) {
                                    CountdownRingView(controller: controller)
                                    HeadphoneStatusCard(
                                        controller: controller,
                                        onOpenScanner: { showScannerSheet = true }
                                    )
                                }
                                .frame(maxWidth: .infinity)

                                VStack(spacing: 22) {
                                    TimerConfigCard(controller: controller)
                                    EngineSettingsCard(controller: controller)
                                    activityTimelineCard
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            // Compact Single-Column Layout for iPad Split View / Slide Over / iPhone
                            VStack(spacing: 18) {
                                HeadphoneStatusCard(
                                    controller: controller,
                                    onOpenScanner: { showScannerSheet = true }
                                )
                                CountdownRingView(controller: controller)
                                TimerConfigCard(controller: controller)
                                EngineSettingsCard(controller: controller)
                                activityTimelineCard
                            }
                        }
                    }
                    .padding(.horizontal, isWideLayout ? 32 : 18)
                    .padding(.top, 18)
                    .padding(.bottom, 34)
                    .frame(maxWidth: 1280)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .sheet(isPresented: $showScannerSheet) {
            DeviceScannerSheet(controller: controller)
        }
    }

    // MARK: - Top Studio Header

    private var topNavigationHeader: some View {
        HStack(spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [AppTheme.cyanAccent, AppTheme.indigoAccent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 42, height: 42)
                        .shadow(color: AppTheme.cyanAccent.opacity(0.35), radius: 8, x: 0, y: 4)

                    Image(systemName: "power")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("W820NB 智眠管家")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)

                        Text("TrollStore Edition")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.cyanAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(AppTheme.cyanAccent.opacity(0.14)))
                    }

                    Text(controller.keepAliveManager.keepAliveModeDescription)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AppTheme.textSecondary)
                }
            }

            Spacer()

            Button {
                AppTheme.lightImpact()
                showScannerSheet = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "terminal.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text("BLE 终端")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                .foregroundColor(AppTheme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(AppTheme.cardSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    // MARK: - Activity Log Card

    private var activityTimelineCard: some View {
        StudioGlassCard(padding: 20, cornerRadius: 24) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AppTheme.emeraldAccent)
                        Text("守护运行日志")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)
                    }
                    Spacer()
                    if !controller.events.isEmpty {
                        Button("清空") {
                            controller.clearEvents()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AppTheme.textMuted)
                    }
                }

                if controller.events.isEmpty {
                    Text("暂无运行事件记录")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.textMuted)
                        .padding(.vertical, 8)
                } else {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(controller.events.prefix(6)) { event in
                            HStack(alignment: .top, spacing: 9) {
                                Circle()
                                    .fill(dotColor(for: event.category))
                                    .frame(width: 7, height: 7)
                                    .padding(.top, 5)

                                Text(Self.logTimeFormatter.string(from: event.date))
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundColor(AppTheme.textMuted)

                                Text(event.message)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(AppTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
    }

    private func dotColor(for category: ActivityTimelineEvent.Category) -> Color {
        switch category {
        case .audio: return AppTheme.emeraldAccent
        case .bluetooth: return AppTheme.cyanAccent
        case .countdown: return AppTheme.amberAccent
        case .poweroff: return AppTheme.coralAccent
        }
    }

    private static let logTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}
