//
//  TimerConfigCard.swift
//  W820NBPowerOff
//

import SwiftUI

struct TimerConfigCard: View {
    @ObservedObject var controller: AutoPowerOffController
    var isCompact: Bool = false
    @State private var showCustomMinuteSheet = false
    @State private var customMinuteInput: String = ""

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: isCompact ? 72 : 80, maximum: 130), spacing: isCompact ? 8 : 10)]
    }

    var body: some View {
        StudioGlassCard(padding: isCompact ? 16 : 20, cornerRadius: isCompact ? 20 : 24) {
            VStack(alignment: .leading, spacing: isCompact ? 14 : 18) {
                // Header + Custom Value Trigger
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                            .font(.system(size: isCompact ? 15 : 16, weight: .bold))
                            .foregroundColor(AppTheme.cyanAccent)
                        Text(isCompact ? "无音频关机时长" : "自定义无音频关机时长")
                            .font(.system(size: isCompact ? 15.5 : 17, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }

                    Spacer(minLength: 4)

                    Button {
                        AppTheme.lightImpact()
                        customMinuteInput = "\(controller.timeoutMinutes)"
                        showCustomMinuteSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(controller.timeoutMinutes) 分钟")
                                .font(.system(size: isCompact ? 13 : 14, weight: .bold, design: .rounded))
                                .lineLimit(1)
                            Image(systemName: "pencil")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(AppTheme.cyanAccent)
                        .padding(.horizontal, isCompact ? 10 : 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.cyanAccent.opacity(0.14))
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .fixedSize()
                }

                // Quick Preset Grid
                LazyVGrid(columns: gridColumns, spacing: isCompact ? 8 : 10) {
                    ForEach(AutoPowerOffController.presetMinuteOptions, id: \.self) { mins in
                        let isSelected = (controller.timeoutMinutes == mins)
                        Button {
                            AppTheme.lightImpact()
                            controller.timeoutMinutes = mins
                        } label: {
                            Text(mins >= 60 && mins % 60 == 0 ? "\(mins / 60) 小时" : "\(mins) 分钟")
                                .font(.system(size: isCompact ? 12.5 : 13, weight: isSelected ? .bold : .semibold, design: .rounded))
                                .foregroundColor(isSelected ? .white : AppTheme.textSecondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, isCompact ? 9 : 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(
                                            isSelected
                                                ? LinearGradient(
                                                    colors: [AppTheme.cyanAccent, AppTheme.indigoAccent],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                                : LinearGradient(
                                                    colors: [Color.white.opacity(0.06), Color.white.opacity(0.04)],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? Color.white.opacity(0.28) : AppTheme.cardBorder,
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }

                // Precision Slider + +/-1 Minute Stepper
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Button {
                            AppTheme.lightImpact()
                            if controller.timeoutMinutes > 1 {
                                controller.timeoutMinutes -= 1
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AppTheme.textPrimary)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                        }
                        .buttonStyle(PlainButtonStyle())

                        Slider(
                            value: Binding(
                                get: { Double(min(180, controller.timeoutMinutes)) },
                                set: { controller.timeoutMinutes = max(1, Int($0.rounded())) }
                            ),
                            in: 1...180,
                            step: 1
                        )
                        .accentColor(AppTheme.cyanAccent)

                        Button {
                            AppTheme.lightImpact()
                            if controller.timeoutMinutes < 720 {
                                controller.timeoutMinutes += 1
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AppTheme.textPrimary)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    HStack {
                        Text("1m")
                        Spacer()
                        Text(isCompact ? "点击右上角可输入最高 720 分钟" : "拖动滑块微调（点击右上角可输入最高 720 分钟）")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer()
                        Text("180m")
                    }
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(AppTheme.textMuted)
                }
            }
        }
        .sheet(isPresented: $showCustomMinuteSheet) {
            CustomMinuteInputSheet(
                initialMinutes: controller.timeoutMinutes,
                onSave: { newMinutes in
                    controller.timeoutMinutes = newMinutes
                }
            )
        }
    }
}

private struct CustomMinuteInputSheet: View {
    @Environment(\.presentationMode) private var presentationMode
    let initialMinutes: Int
    let onSave: (Int) -> Void

    @State private var textValue: String = ""

    var parsedMinutes: Int? {
        guard let v = Int(textValue.trimmingCharacters(in: .whitespacesAndNewlines)),
              v >= 1, v <= 720 else {
            return nil
        }
        return v
    }

    var body: some View {
        NavigationView {
            ZStack {
                LinearGradient(
                    colors: [AppTheme.canvasTop, AppTheme.canvasBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 22) {
                    VStack(spacing: 8) {
                        Text("输入精确自动关机分钟数")
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.textPrimary)
                        Text("支持设置 1 至 720 分钟（最长 12 小时）无音频输出后自动关机")
                            .font(.system(size: 13))
                            .foregroundColor(AppTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 12)

                    HStack(spacing: 10) {
                        TextField("例如 25", text: $textValue)
                            .keyboardType(.numberPad)
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.cyanAccent)
                            .multilineTextAlignment(.center)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color.white.opacity(0.07))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(AppTheme.cyanAccent.opacity(0.45), lineWidth: 1.2)
                            )

                        Text("分钟")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundColor(AppTheme.textSecondary)
                            .fixedSize()
                    }
                    .frame(maxWidth: 260)

                    // Quick Stepper Chips sized safely for 320pt Slide Over sheets
                    HStack(spacing: 6) {
                        ForEach([-10, -5, 5, 10, 30], id: \.self) { delta in
                            Button {
                                AppTheme.lightImpact()
                                let base = Int(textValue) ?? initialMinutes
                                let updated = max(1, min(720, base + delta))
                                textValue = "\(updated)"
                            } label: {
                                Text(delta > 0 ? "+\(delta)m" : "\(delta)m")
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                    .foregroundColor(AppTheme.textPrimary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule().fill(Color.white.opacity(0.09))
                                    )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .frame(maxWidth: 320)

                    Button {
                        if let valid = parsedMinutes {
                            AppTheme.mediumImpact()
                            onSave(valid)
                            presentationMode.wrappedValue.dismiss()
                        }
                    } label: {
                        Text("确认应用")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(maxWidth: 320)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: parsedMinutes != nil
                                                ? [AppTheme.cyanAccent, AppTheme.indigoAccent]
                                                : [Color.gray.opacity(0.4), Color.gray.opacity(0.3)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                            )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(parsedMinutes == nil)

                    Spacer()
                }
                .padding(18)
            }
            .navigationBarTitle("自定义时长", displayMode: .inline)
            .navigationBarItems(trailing: Button("关闭") {
                presentationMode.wrappedValue.dismiss()
            })
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .preferredColorScheme(.dark)
        .onAppear {
            textValue = "\(initialMinutes)"
        }
    }
}
