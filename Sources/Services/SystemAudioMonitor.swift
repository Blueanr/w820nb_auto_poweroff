//
//  SystemAudioMonitor.swift
//  W820NBPowerOff
//
//  Zero-pollution iPadOS 15 audio output detector:
//  - Never activates an audio playback session itself (so it never drains W820NB A2DP battery
//    and never causes false-positive self-detection on isOtherAudioPlaying).
//  - Fuses AVAudioSession.isOtherAudioPlaying + secondaryAudioShouldBeSilencedHint +
//    MediaRemote.framework system Now Playing state + Bluetooth A2DP/HFP route inspection.
//

import Foundation
import AVFoundation
import UIKit

final class SystemAudioMonitor: ObservableObject {
    @Published private(set) var isSystemAudioPlaying: Bool = false
    @Published private(set) var avSessionOtherAudioPlaying: Bool = false
    @Published private(set) var mediaRemoteIsPlaying: Bool = false
    @Published private(set) var nowPlayingTitle: String?
    @Published private(set) var nowPlayingArtist: String?
    @Published private(set) var activeOutputPortName: String = "iPad 扬声器"
    @Published private(set) var activeOutputPortType: AVAudioSession.Port = .builtInSpeaker
    @Published private(set) var isBluetoothAudioRouted: Bool = false
    @Published private(set) var isEdifierAudioRouted: Bool = false

    var onAudioStateChanged: ((Bool) -> Void)?
    var onRouteChanged: (() -> Void)?

    init() {
        setupObservers()
        refreshNow()
    }

    private func setupObservers() {
        let nc = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        nc.addObserver(
            self,
            selector: #selector(handleAudioRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: session
        )

        nc.addObserver(
            self,
            selector: #selector(handleSecondaryAudioHint(_:)),
            name: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: session
        )

        nc.addObserver(
            self,
            selector: #selector(handleMediaServicesReset(_:)),
            name: AVAudioSession.mediaServicesWereResetNotification,
            object: session
        )

        nc.addObserver(
            self,
            selector: #selector(handleAppForeground(_:)),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )

        // Start MediaRemote private framework observer (supported natively on iOS 15.0.2 + TrollStore)
        SystemBridge.shared().startMediaRemoteMonitoring { [weak self] isPlaying, title, artist in
            guard let self = self else { return }
            self.mediaRemoteIsPlaying = isPlaying
            self.nowPlayingTitle = title
            self.nowPlayingArtist = artist
            self.evaluateCombinedPlaybackState()
        }
    }

    @objc private func handleAudioRouteChange(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.refreshRouteState()
            self?.refreshNow()
            self?.onRouteChanged?()
        }
    }

    @objc private func handleSecondaryAudioHint(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.refreshNow()
        }
    }

    @objc private func handleMediaServicesReset(_ note: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshNow()
        }
    }

    @objc private func handleAppForeground(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.refreshNow()
        }
    }

    /// Polls both AVAudioSession and MediaRemote without activating any local audio stream.
    func refreshNow() {
        refreshRouteState()

        let session = AVAudioSession.sharedInstance()
        let otherPlaying = session.isOtherAudioPlaying || session.secondaryAudioShouldBeSilencedHint
        self.avSessionOtherAudioPlaying = otherPlaying

        if SystemBridge.shared().isMediaRemoteAvailable {
            SystemBridge.shared().queryMediaRemoteState { [weak self] mrPlaying, title, artist in
                guard let self = self else { return }
                self.mediaRemoteIsPlaying = mrPlaying
                self.nowPlayingTitle = title
                self.nowPlayingArtist = artist
                self.evaluateCombinedPlaybackState()
            }
        } else {
            evaluateCombinedPlaybackState()
        }
    }

    private func refreshRouteState() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let primary = outputs.first else {
            activeOutputPortName = "无音频输出设备"
            activeOutputPortType = .builtInSpeaker
            isBluetoothAudioRouted = false
            isEdifierAudioRouted = false
            return
        }

        activeOutputPortName = primary.portName
        activeOutputPortType = primary.portType

        let btPorts: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE]
        let isBT = outputs.contains(where: { btPorts.contains($0.portType) })
        isBluetoothAudioRouted = isBT

        let isEdifier = outputs.contains(where: { port in
            btPorts.contains(port.portType) && EdifierBLEManager.isEdifierName(port.portName)
        })
        isEdifierAudioRouted = isEdifier
    }

    private func evaluateCombinedPlaybackState() {
        let combined = avSessionOtherAudioPlaying || mediaRemoteIsPlaying
        if combined != isSystemAudioPlaying {
            isSystemAudioPlaying = combined
            onAudioStateChanged?(combined)
        }
    }

    var nowPlayingSummary: String? {
        guard isSystemAudioPlaying else { return nil }
        if let title = nowPlayingTitle, !title.isEmpty {
            if let artist = nowPlayingArtist, !artist.isEmpty {
                return "\(title) — \(artist)"
            }
            return title
        }
        return "检测到系统音频流输出"
    }
}
