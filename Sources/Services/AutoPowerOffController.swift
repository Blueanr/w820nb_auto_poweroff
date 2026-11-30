//
//  AutoPowerOffController.swift
//  W820NBPowerOff
//

import Foundation
import Combine
import UserNotifications
import UIKit

struct ActivityTimelineEvent: Identifiable, Equatable {
    enum Category {
        case audio
        case bluetooth
        case countdown
        case poweroff
    }

    let id = UUID()
    let date: Date
    let category: Category
    let message: String
}

final class AutoPowerOffController: ObservableObject {
    enum MonitorPhase: Equatable {
        case disabled
        case waitingForHeadphones
        case audioPlaying
        case countingDown
        case sendingPowerOff
        case poweredOffSuccess
    }

    // Sub-services
    let bleManager = EdifierBLEManager()
    let audioMonitor = SystemAudioMonitor()
    let keepAliveManager = BackgroundKeepAliveManager()

    // Persisted User Settings
    @Published var isAutoPowerOffEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAutoPowerOffEnabled, forKey: Keys.enabled)
            handleConfigurationChanged(resetIdleClock: true)
        }
    }

    @Published var timeoutMinutes: Int {
        didSet {
            let clamped = max(1, min(720, timeoutMinutes))
            if timeoutMinutes != clamped {
                timeoutMinutes = clamped
                return
            }
            UserDefaults.standard.set(timeoutMinutes, forKey: Keys.timeoutMinutes)
            handleTimeoutMinutesUpdated()
        }
    }

    @Published var requireBluetoothAudioRoute: Bool {
        didSet {
            UserDefaults.standard.set(requireBluetoothAudioRoute, forKey: Keys.requireBTRoute)
            evaluateState()
        }
    }

    @Published var enablePreShutdownNotification: Bool {
        didSet {
            UserDefaults.standard.set(enablePreShutdownNotification, forKey: Keys.preNotify)
            if enablePreShutdownNotification {
                requestNotificationPermissionIfNeeded()
            }
        }
    }

    @Published var enableHardwareTimerSync: Bool {
        didSet {
            UserDefaults.standard.set(enableHardwareTimerSync, forKey: Keys.hwTimerSync)
            if !enableHardwareTimerSync {
                bleManager.syncHardwareShutdownTimer(minutes: nil)
            } else if phase == .countingDown {
                let remainingMins = max(1, Int(ceil(Double(remainingSeconds) / 60.0)))
                bleManager.syncHardwareShutdownTimer(minutes: remainingMins)
            }
        }
    }

    @Published var enableLocationKeepAlive: Bool {
        didSet {
            UserDefaults.standard.set(enableLocationKeepAlive, forKey: Keys.locationKeepAlive)
            syncKeepAlivePolicy()
        }
    }

    // Live State
    @Published private(set) var phase: MonitorPhase = .waitingForHeadphones
    @Published private(set) var remainingSeconds: Int = 900
    @Published private(set) var idleStartedAt: Date?
    @Published private(set) var lastPowerOffDate: Date?
    @Published private(set) var events: [ActivityTimelineEvent] = []

    static let presetMinuteOptions: [Int] = [5, 10, 15, 20, 30, 45, 60, 90, 120]

    private enum Keys {
        static let enabled = "autopoweroff.enabled"
        static let timeoutMinutes = "autopoweroff.timeoutMinutes"
        static let requireBTRoute = "autopoweroff.requireBTRoute"
        static let preNotify = "autopoweroff.preNotify"
        static let hwTimerSync = "autopoweroff.hwTimerSync"
        static let locationKeepAlive = "autopoweroff.locationKeepAlive"
    }

    private var tickTimer: DispatchSourceTimer?
    private var tickCounter: Int = 0
    private var didSendPreWarningForCurrentCycle = false
    private var lastSyncedHardwareState: Bool?
    private var cancellables = Set<AnyCancellable>()

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.enabled) == nil {
            defaults.set(true, forKey: Keys.enabled)
        }
        if defaults.object(forKey: Keys.timeoutMinutes) == nil {
            defaults.set(15, forKey: Keys.timeoutMinutes)
        }
        if defaults.object(forKey: Keys.requireBTRoute) == nil {
            defaults.set(true, forKey: Keys.requireBTRoute)
        }
        if defaults.object(forKey: Keys.preNotify) == nil {
            defaults.set(true, forKey: Keys.preNotify)
        }
        if defaults.object(forKey: Keys.hwTimerSync) == nil {
            defaults.set(false, forKey: Keys.hwTimerSync)
        }
        if defaults.object(forKey: Keys.locationKeepAlive) == nil {
            defaults.set(false, forKey: Keys.locationKeepAlive)
        }

        let initialMinutes = max(1, min(720, defaults.integer(forKey: Keys.timeoutMinutes)))
        self.isAutoPowerOffEnabled = defaults.bool(forKey: Keys.enabled)
        self.timeoutMinutes = initialMinutes
        self.requireBluetoothAudioRoute = defaults.bool(forKey: Keys.requireBTRoute)
        self.enablePreShutdownNotification = defaults.bool(forKey: Keys.preNotify)
        self.enableHardwareTimerSync = defaults.bool(forKey: Keys.hwTimerSync)
        self.enableLocationKeepAlive = defaults.bool(forKey: Keys.locationKeepAlive)
        self.remainingSeconds = initialMinutes * 60

        bindSubServices()
        requestNotificationPermissionIfNeeded()
        syncKeepAlivePolicy()
        startMasterTimer()
        logEvent(.bluetooth, "监测引擎已启动（目标时长：\(initialMinutes) 分钟无音频自动关机）")
        evaluateState()
    }

    private func bindSubServices() {
        // Forward nested ObservableObject changes so SwiftUI views refresh seamlessly on iOS 15
        bleManager.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        audioMonitor.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        keepAliveManager.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        bleManager.$connectionState
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newState in
                guard let self = self else { return }
                if case .connected(let name) = newState {
                    self.logEvent(.bluetooth, "已连接漫步者耳机 BLE 通道：\(name)")
                    if self.phase == .poweredOffSuccess {
                        self.phase = .waitingForHeadphones
                    }
                }
                self.evaluateState()
            }
            .store(in: &cancellables)

        audioMonitor.onAudioStateChanged = { [weak self] isPlaying in
            guard let self = self else { return }
            if isPlaying {
                self.logEvent(.audio, "检测到音频输出开始，静音倒计时已自动重置")
            } else {
                self.logEvent(.audio, "音频输出已停止，准备进入静音计时")
            }
            self.evaluateState()
        }

        audioMonitor.onRouteChanged = { [weak self] in
            guard let self = self else { return }
            if self.audioMonitor.isEdifierAudioRouted && !self.bleManager.connectionState.isConnected {
                self.bleManager.attemptAutoReconnect()
            }
            self.evaluateState()
        }
    }

    // MARK: - Master 1Hz Monotonic Timer

    private func startMasterTimer() {
        tickTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 1.0, repeating: 1.0, leeway: .milliseconds(150))
        timer.setEventHandler { [weak self] in
            self?.onSecondTick()
        }
        timer.resume()
        tickTimer = timer
    }

    private func onSecondTick() {
        tickCounter += 1

        // Poll audio state every 2 seconds to catch apps that don't fire NowPlaying notifications (e.g. WebAudio / games)
        if tickCounter % 2 == 0 {
            audioMonitor.refreshNow()
        }

        // BLE battery & connection heartbeat every 45 seconds when monitoring is enabled
        if isAutoPowerOffEnabled && tickCounter % 45 == 0 {
            if isTargetHeadphonePresent {
                bleManager.queryBatteryHeartbeat()
            }
        }

        evaluateState()
    }

    // MARK: - Core State Machine

    var isTargetHeadphonePresent: Bool {
        if requireBluetoothAudioRoute {
            return audioMonitor.isEdifierAudioRouted || (audioMonitor.isBluetoothAudioRouted && bleManager.connectionState.isConnected)
        } else {
            return bleManager.connectionState.isConnected || audioMonitor.isEdifierAudioRouted
        }
    }

    var totalTimeoutSeconds: Int {
        max(60, timeoutMinutes * 60)
    }

    var countdownProgress: Double {
        guard totalTimeoutSeconds > 0 else { return 1.0 }
        switch phase {
        case .countingDown:
            return min(1.0, max(0.0, Double(remainingSeconds) / Double(totalTimeoutSeconds)))
        case .sendingPowerOff, .poweredOffSuccess:
            return 0.0
        default:
            return 1.0
        }
    }

    var formattedCountdown: String {
        let hours = remainingSeconds / 3600
        let mins = (remainingSeconds % 3600) / 60
        let secs = remainingSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    var estimatedShutdownTimeText: String? {
        guard phase == .countingDown, let start = idleStartedAt else { return nil }
        let fireDate = start.addingTimeInterval(TimeInterval(totalTimeoutSeconds))
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: fireDate)
    }

    func resetIdleTimerManually() {
        if phase == .countingDown || phase == .poweredOffSuccess {
            idleStartedAt = Date()
            didSendPreWarningForCurrentCycle = false
            remainingSeconds = totalTimeoutSeconds
            if enableHardwareTimerSync {
                bleManager.syncHardwareShutdownTimer(minutes: timeoutMinutes)
            }
            logEvent(.countdown, "已手动重置 \(timeoutMinutes) 分钟静音倒计时")
            evaluateState()
        }
    }

    func triggerImmediatePowerOff() {
        logEvent(.poweroff, "用户手动触发立即关机指令 (0xCE)")
        executeShutdownSequence(isAutomatic: false)
    }

    private func handleConfigurationChanged(resetIdleClock: Bool) {
        if resetIdleClock {
            idleStartedAt = nil
            didSendPreWarningForCurrentCycle = false
            remainingSeconds = totalTimeoutSeconds
        }
        syncKeepAlivePolicy()
        evaluateState()
    }

    private func handleTimeoutMinutesUpdated() {
        if let start = idleStartedAt, phase == .countingDown {
            let elapsed = Int(Date().timeIntervalSince(start))
            let newTotal = totalTimeoutSeconds
            if newTotal <= elapsed + 10 {
                // Prevent accidental instant poweroff while user is dragging the slider down
                idleStartedAt = Date()
                remainingSeconds = newTotal
            } else {
                remainingSeconds = newTotal - elapsed
            }
            didSendPreWarningForCurrentCycle = false
            if enableHardwareTimerSync {
                let mins = max(1, Int(ceil(Double(remainingSeconds) / 60.0)))
                bleManager.syncHardwareShutdownTimer(minutes: mins)
            }
        } else {
            remainingSeconds = totalTimeoutSeconds
        }
    }

    private func syncKeepAlivePolicy() {
        keepAliveManager.setKeepAliveEnabled(
            isAutoPowerOffEnabled,
            allowLocationFallback: enableLocationKeepAlive
        )
    }

    func evaluateState() {
        if phase == .sendingPowerOff {
            return
        }

        guard isAutoPowerOffEnabled else {
            if phase != .disabled {
                phase = .disabled
                idleStartedAt = nil
                remainingSeconds = totalTimeoutSeconds
                syncHardwareTimerForActiveListeningIfNeeded()
            }
            return
        }

        guard isTargetHeadphonePresent else {
            if phase == .poweredOffSuccess {
                if let offDate = lastPowerOffDate, Date().timeIntervalSince(offDate) > 12 {
                    phase = .waitingForHeadphones
                }
            } else {
                phase = .waitingForHeadphones
            }
            idleStartedAt = nil
            didSendPreWarningForCurrentCycle = false
            remainingSeconds = totalTimeoutSeconds
            lastSyncedHardwareState = nil
            return
        }

        // Headphones are connected; check if audio is playing
        if audioMonitor.isSystemAudioPlaying {
            if phase != .audioPlaying {
                phase = .audioPlaying
            }
            idleStartedAt = nil
            didSendPreWarningForCurrentCycle = false
            remainingSeconds = totalTimeoutSeconds
            syncHardwareTimerForActiveListeningIfNeeded()
            return
        }

        // Headphones are connected AND no audio is playing -> Count down!
        if phase == .poweredOffSuccess {
            // Avoid re-firing poweroff continuously right after shutting down while iOS A2DP route takes a few seconds to drop
            return
        }

        if idleStartedAt == nil {
            idleStartedAt = Date()
            didSendPreWarningForCurrentCycle = false
            logEvent(.countdown, "开始静音倒计时（\(timeoutMinutes) 分钟后自动关机）")
            if enableHardwareTimerSync && lastSyncedHardwareState != true {
                // Sync hardware timer with +1 min grace so software 0xCE fires cleanly first unless out of range
                bleManager.syncHardwareShutdownTimer(minutes: timeoutMinutes + 1)
                lastSyncedHardwareState = true
            }
        }

        phase = .countingDown
        let elapsed = Int(Date().timeIntervalSince(idleStartedAt ?? Date()))
        let left = max(0, totalTimeoutSeconds - elapsed)
        remainingSeconds = left

        // Pre-shutdown warning notification at 60s remaining (when total timeout >= 2 min)
        if enablePreShutdownNotification,
           totalTimeoutSeconds >= 120,
           left <= 60,
           left > 0,
           !didSendPreWarningForCurrentCycle {
            didSendPreWarningForCurrentCycle = true
            sendLocalNotification(
                title: "漫步者耳机即将自动关机",
                body: "已连续无音频输出，耳机将在 \(left) 秒后自动关闭。播放任意音频即可取消。"
            )
        }

        // Ensure BLE link is warmed up 15s before countdown hits zero
        if left == 15 && !bleManager.isCommandChannelReady {
            bleManager.attemptAutoReconnect()
        }

        if left <= 0 {
            logEvent(.poweroff, "连续 \(timeoutMinutes) 分钟无音频输出，触发自动关机 (0xCE)")
            executeShutdownSequence(isAutomatic: true)
        }
    }

    private func syncHardwareTimerForActiveListeningIfNeeded() {
        if enableHardwareTimerSync, lastSyncedHardwareState != false {
            bleManager.syncHardwareShutdownTimer(minutes: nil)
            lastSyncedHardwareState = false
        }
    }

    private func executeShutdownSequence(isAutomatic: Bool) {
        phase = .sendingPowerOff
        idleStartedAt = nil
        remainingSeconds = 0

        bleManager.executePowerOff { [weak self] success in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if success {
                    self.phase = .poweredOffSuccess
                    self.lastPowerOffDate = Date()
                    self.logEvent(.poweroff, "关机指令 (AA 01 CE 21 92) 已成功发送至漫步者耳机")
                    if isAutomatic {
                        self.sendLocalNotification(
                            title: "漫步者 W820NB 已自动关机",
                            body: "因连续 \(self.timeoutMinutes) 分钟无音频输出，已为您自动关闭耳机电源以节省电量。"
                        )
                    }
                } else {
                    self.phase = .waitingForHeadphones
                    self.remainingSeconds = self.totalTimeoutSeconds
                    self.logEvent(.poweroff, "自动关机发送失败：未能连接耳机 BLE 通道")
                    if isAutomatic {
                        self.sendLocalNotification(
                            title: "耳机自动关机未能送达",
                            body: "未能建立漫步者 BLE 控制连接，请确认耳机已在应用内完成首次配对绑定。"
                        )
                    }
                }
            }
        }
    }

    // MARK: - Notifications & Event Log

    private func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendLocalNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil // Crucial: silent banner notification so we don't trigger audio playback ourselves!

        let req = UNNotificationRequest(
            identifier: "w820nb.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    private func logEvent(_ category: ActivityTimelineEvent.Category, _ message: String) {
        let item = ActivityTimelineEvent(date: Date(), category: category, message: message)
        events.insert(item, at: 0)
        if events.count > 80 {
            events.removeLast(events.count - 80)
        }
    }

    func clearEvents() {
        events.removeAll()
    }
}
