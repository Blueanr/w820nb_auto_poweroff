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
            let containerWidth = proxy.size.width > 0 ? proxy.size.width : 320
            let isWideLayout = containerWidth >= 740
            let isCompact = containerWidth < 400
            let horizontalPad: CGFloat = isWideLayout ? 32 : (isCompact ? 14 : 18)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: isCompact ? 14 : 20) {
                    topNavigationHeader(isCompact: isCompact)

                    if isWideLayout {
                        // Optimized Two-Column Studio Layout for iPad Pro 11" (Landscape & Portrait)
                        HStack(alignment: .top, spacing: 22) {
                            VStack(spacing: 22) {
                                CountdownRingView(controller: controller, isCompact: false)
                                HeadphoneStatusCard(
                                    controller: controller,
                                    isCompact: false,
                                    onOpenScanner: { showScannerSheet = true }
                                )
                            }
                            .frame(maxWidth: .infinity)

                            VStack(spacing: 22) {
                                TimerConfigCard(controller: controller, isCompact: false)
                                EngineSettingsCard(controller: controller, isCompact: false)
                                activityTimelineCard(isCompact: false)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        // Responsive Single-Column Layout for iPad Slide Over (320pt) / Split View / iPhone
                        VStack(spacing: isCompact ? 14 : 18) {
                            HeadphoneStatusCard(
                                controller: controller,
                                isCompact: isCompact,
                                onOpenScanner: { showScannerSheet = true }
                            )
                            CountdownRingView(controller: controller, isCompact: isCompact)
                            TimerConfigCard(controller: controller, isCompact: isCompact)
                            EngineSettingsCard(controller: controller, isCompact: isCompact)
                            activityTimelineCard(isCompact: isCompact)
                        }
                    }
                }
                .padding(.horizontal, horizontalPad)
                .padding(.top, isCompact ? 12 : 18)
                .padding(.bottom, isCompact ? 24 : 34)
                .frame(maxWidth: min(containerWidth, 1280))
                .frame(width: containerWidth)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [AppTheme.canvasTop, AppTheme.canvasBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    Circle()
                        .fill(AppTheme.cyanAccent.opacity(0.09))
                        .frame(width: 360, height: 360)
                        .blur(radius: 85)
                        .offset(x: -containerWidth * 0.30, y: -proxy.size.height * 0.25)

                    Circle()
                        .fill(AppTheme.indigoAccent.opacity(0.10))
                        .frame(width: 380, height: 380)
                        .blur(radius: 90)
                        .offset(x: containerWidth * 0.30, y: proxy.size.height * 0.25)
                }
                .frame(width: containerWidth, height: max(1, proxy.size.height))
                .clipped()
                .allowsHitTesting(false)
                .ignoresSafeArea()
            )
        }
        .sheet(isPresented: $showScannerSheet) {
            DeviceScannerSheet(controller: controller)
        }
    }

    // MARK: - Top Studio Header

    private func topNavigationHeader(isCompact: Bool) -> some View {
        HStack(spacing: isCompact ? 10 : 14) {
            ZStack {
                RoundedRectangle(cornerRadius: isCompact ? 12 : 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AppTheme.cyanAccent, AppTheme.indigoAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: isCompact ? 36 : 42, height: isCompact ? 36 : 42)
                    .shadow(color: AppTheme.cyanAccent.opacity(0.35), radius: 8, x: 0, y: 4)

                Image(systemName: "power")
                    .font(.system(size: isCompact ? 16 : 19, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("W820NB 智眠管家")
                        .font(.system(size: isCompact ? 17 : 22, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if !isCompact {
                        Text("TrollStore Edition")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.cyanAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(AppTheme.cyanAccent.opacity(0.14)))
                            .fixedSize()
                    }
                }

                Text(controller.keepAliveManager.keepAliveModeDescription)
                    .font(.system(size: isCompact ? 11 : 12, weight: .medium))
                    .foregroundColor(AppTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                AppTheme.lightImpact()
                showScannerSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "terminal.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(isCompact ? "终端" : "BLE 终端")
                        .font(.system(size: isCompact ? 12 : 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundColor(AppTheme.textPrimary)
                .padding(.horizontal, isCompact ? 10 : 14)
                .padding(.vertical, isCompact ? 8 : 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTheme.cardSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                )
            }
            .buttonStyle(PlainButtonStyle())
            .fixedSize()
        }
    }

    // MARK: - Activity Log Card

    private func activityTimelineCard(isCompact: Bool) -> some View {
        StudioGlassCard(padding: isCompact ? 16 : 20, cornerRadius: isCompact ? 20 : 24) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AppTheme.emeraldAccent)
                        Text("守护运行日志")
                            .font(.system(size: isCompact ? 15 : 16, weight: .bold, design: .rounded))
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
                        .padding(.vertical, 6)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(controller.events.prefix(6)) { event in
                            HStack(alignment: .top, spacing: 8) {
                                Circle()
                                    .fill(dotColor(for: event.category))
                                    .frame(width: 7, height: 7)
                                    .padding(.top, 5)

                                Text(Self.logTimeFormatter.string(from: event.date))
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundColor(AppTheme.textMuted)
                                    .fixedSize()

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
