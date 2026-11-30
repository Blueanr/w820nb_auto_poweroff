//
//  BackgroundKeepAliveManager.swift
//  W820NBPowerOff
//
//  Multi-layer zero-audio-pollution background keep-alive tailored for iPadOS 15.0.2 + TrollStore:
//  1. BKSProcessAssertion with Unlimited reason (unlocked by com.apple.multitasking.unlimitedassertions)
//  2. UIApplication background task expiration auto-renewal bridge
//  3. Optional ultra-low-power CoreLocation (3km accuracy) background anchor
//

import Foundation
import UIKit
import CoreLocation

final class BackgroundKeepAliveManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isAssertionActive: Bool = false
    @Published private(set) var isLocationKeepAliveRunning: Bool = false
    @Published private(set) var keepAliveModeDescription: String = "待机中"

    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var locationManager: CLLocationManager?
    private var isMonitoringDesired: Bool = false
    private var useLocationFallback: Bool = false

    override init() {
        super.init()
        setupLifecycleNotifications()
    }

    private func setupLifecycleNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    func setKeepAliveEnabled(_ enabled: Bool, allowLocationFallback: Bool) {
        self.isMonitoringDesired = enabled
        self.useLocationFallback = allowLocationFallback

        if enabled {
            acquireProcessAssertion()
            if allowLocationFallback {
                startLowPowerLocationAnchor()
            } else {
                stopLowPowerLocationAnchor()
            }
            if UIApplication.shared.applicationState == .background {
                beginSystemBackgroundTask()
            }
        } else {
            releaseAllKeepAliveResources()
        }
        updateStatusSummary()
    }

    private func acquireProcessAssertion() {
        _ = SystemBridge.shared().acquireUnlimitedBackgroundAssertion(withName: "com.blueanr.w820nbpoweroff.idlemonitor") { [weak self] acquired in
            guard let self = self else { return }
            self.isAssertionActive = acquired
            self.updateStatusSummary()
        }
    }

    private func beginSystemBackgroundTask() {
        endSystemBackgroundTask()
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "W820NBIdleCountdown") { [weak self] in
            guard let self = self else { return }
            self.endSystemBackgroundTask()
            if self.isMonitoringDesired {
                self.acquireProcessAssertion()
                self.beginSystemBackgroundTask()
            }
        }
    }

    private func endSystemBackgroundTask() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
    }

    private func startLowPowerLocationAnchor() {
        if locationManager == nil {
            let mgr = CLLocationManager()
            mgr.delegate = self
            mgr.desiredAccuracy = kCLLocationAccuracyThreeKilometers
            mgr.distanceFilter = 1000
            mgr.pausesLocationUpdatesAutomatically = false
            mgr.allowsBackgroundLocationUpdates = true
            locationManager = mgr
        }

        guard let mgr = locationManager else { return }
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) {
            status = mgr.authorizationStatus
        } else {
            status = CLLocationManager.authorizationStatus()
        }

        switch status {
        case .notDetermined:
            mgr.requestAlwaysAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            mgr.startUpdatingLocation()
            mgr.startMonitoringSignificantLocationChanges()
            isLocationKeepAliveRunning = true
        default:
            isLocationKeepAliveRunning = false
        }
    }

    private func stopLowPowerLocationAnchor() {
        locationManager?.stopUpdatingLocation()
        locationManager?.stopMonitoringSignificantLocationChanges()
        isLocationKeepAliveRunning = false
    }

    func releaseAllKeepAliveResources() {
        SystemBridge.shared().invalidateBackgroundAssertion()
        isAssertionActive = false
        endSystemBackgroundTask()
        stopLowPowerLocationAnchor()
        updateStatusSummary()
    }

    @objc private func appDidEnterBackground() {
        guard isMonitoringDesired else { return }
        acquireProcessAssertion()
        beginSystemBackgroundTask()
        if useLocationFallback {
            startLowPowerLocationAnchor()
        }
        updateStatusSummary()
    }

    @objc private func appWillEnterForeground() {
        endSystemBackgroundTask()
        if isMonitoringDesired && !SystemBridge.shared().hasActiveAssertion {
            acquireProcessAssertion()
        }
        updateStatusSummary()
    }

    private func updateStatusSummary() {
        guard isMonitoringDesired else {
            keepAliveModeDescription = "自动关机未启用"
            return
        }
        if isAssertionActive && isLocationKeepAliveRunning {
            keepAliveModeDescription = "TrollStore 无限断言 + BLE + 低功耗定位三重驻留"
        } else if isAssertionActive {
            keepAliveModeDescription = "TrollStore 系统级无限断言 + BLE 驻留已激活"
        } else if isLocationKeepAliveRunning {
            keepAliveModeDescription = "BLE 后台中心 + 低功耗定位驻留已激活"
        } else {
            keepAliveModeDescription = "BLE 后台中心模式运行中"
        }
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if isMonitoringDesired && useLocationFallback {
            startLowPowerLocationAnchor()
            updateStatusSummary()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // No-op: used purely to keep runloop alive without touching audio output
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Ignore transient Wi-Fi positioning errors on indoor iPad
    }
}
