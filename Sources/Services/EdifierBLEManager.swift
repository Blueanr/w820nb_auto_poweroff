//
//  EdifierBLEManager.swift
//  W820NBPowerOff
//

import Foundation
import CoreBluetooth
import Combine

struct DiscoveredBLEDevice: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var isEdifierCandidate: Bool
    var advertisedServices: [String]
    var lastSeen: Date

    var signalLevel: Int {
        if rssi >= -60 { return 4 }
        if rssi >= -72 { return 3 }
        if rssi >= -84 { return 2 }
        return 1
    }
}

struct PacketLogItem: Identifiable, Equatable {
    enum Direction: String {
        case tx = "TX"
        case rx = "RX"
        case info = "SYS"
    }

    let id = UUID()
    let timestamp: Date
    let direction: Direction
    let summary: String
    let hexPayload: String
}

final class EdifierBLEManager: NSObject, ObservableObject {
    enum ConnectionState: Equatable {
        case bluetoothOff
        case unauthorized
        case disconnected
        case scanning
        case connecting(String)
        case connected(String)

        var isConnected: Bool {
            if case .connected = self { return true }
            return false
        }

        var statusText: String {
            switch self {
            case .bluetoothOff: return "系统蓝牙已关闭"
            case .unauthorized: return "未授予蓝牙权限"
            case .disconnected: return "BLE 未连接"
            case .scanning: return "正在搜索耳机 BLE..."
            case .connecting(let name): return "正在连接 \(name)..."
            case .connected(let name): return "已连接 · \(name)"
            }
        }
    }

    // Published State
    @Published private(set) var connectionState: ConnectionState = .disconnected
    @Published private(set) var discoveredDevices: [DiscoveredBLEDevice] = []
    @Published private(set) var detectedModel: EdifierModelProfile = .w820nb
    @Published private(set) var batteryPercent: Int?
    @Published private(set) var noiseMode: EdifierNoiseMode = .ancReduction
    @Published private(set) var ambientLevel: Int = 0
    @Published private(set) var isGameModeOn: Bool = false
    @Published private(set) var firmwareVersion: String?
    @Published private(set) var classicMACAddress: String?
    @Published private(set) var headphoneCustomName: String?
    @Published private(set) var hardwareTimerMinutes: Int?
    @Published private(set) var packetLogs: [PacketLogItem] = []
    @Published var autoConnectEnabled: Bool {
        didSet { UserDefaults.standard.set(autoConnectEnabled, forKey: Keys.autoConnect) }
    }

    // Callbacks
    var onPowerOffCommandSent: ((Bool) -> Void)?

    // Persistence Keys
    private enum Keys {
        static let savedPeripheralUUID = "edifier.savedPeripheralUUID"
        static let savedPeripheralName = "edifier.savedPeripheralName"
        static let autoConnect = "edifier.autoConnectEnabled"
        static let restoreIdentifier = "com.blueanr.w820nbpoweroff.ble.central"
    }

    private var centralManager: CBCentralManager!
    private var peripheralMap: [UUID: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?
    private var rxCharacteristic: CBCharacteristic?
    private var txCharacteristic: CBCharacteristic?

    private var rxBuffer = Data()
    private var rxCleanupWorkItem: DispatchWorkItem?
    private var scanStopWorkItem: DispatchWorkItem?
    private var pendingPowerOffWorkItem: DispatchWorkItem?
    private var pendingPowerOffRequested = false
    private var includeAllDevicesInScan = false

    private let maxPacketChunkLength = 20
    private let chunkDelayInterval: TimeInterval = 0.05

    var savedPeripheralUUID: UUID? {
        guard let str = UserDefaults.standard.string(forKey: Keys.savedPeripheralUUID) else { return nil }
        return UUID(uuidString: str)
    }

    var savedPeripheralName: String? {
        UserDefaults.standard.string(forKey: Keys.savedPeripheralName)
    }

    var isCommandChannelReady: Bool {
        activePeripheral?.state == .connected && txCharacteristic != nil
    }

    override init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.autoConnect) == nil {
            defaults.set(true, forKey: Keys.autoConnect)
        }
        self.autoConnectEnabled = defaults.bool(forKey: Keys.autoConnect)
        super.init()

        self.centralManager = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [
                CBCentralManagerOptionShowPowerAlertKey: true,
                CBCentralManagerOptionRestoreIdentifierKey: Keys.restoreIdentifier
            ]
        )
    }

    // MARK: - Connection & Discovery API

    func attemptAutoReconnect() {
        guard centralManager.state == .poweredOn else { return }
        if isCommandChannelReady { return }

        // 1. Try saved UUID first (instant, works in background without active advertising)
        if let savedUUID = savedPeripheralUUID {
            let retrieved = centralManager.retrievePeripherals(withIdentifiers: [savedUUID])
            if let peripheral = retrieved.first {
                peripheralMap[peripheral.identifier] = peripheral
                appendLog(.info, summary: "尝试重连已绑定耳机", hex: peripheral.identifier.uuidString)
                connect(to: peripheral)
                // Also run a short passive scan in case Edifier randomized its BLE address
                startScan(includeAllDevices: false, duration: 8)
                return
            }
        }

        // 2. Check system-connected GATT peripherals matching Edifier services
        let serviceUUIDs = EdifierProtocol.knownServiceUUIDStrings.map { CBUUID(string: $0) }
            + [CBUUID(string: "180F"), CBUUID(string: "180A")]
        let systemConnected = centralManager.retrieveConnectedPeripherals(withServices: serviceUUIDs)
        for peripheral in systemConnected {
            let pName = peripheral.name ?? ""
            if Self.isEdifierName(pName) || peripheral.identifier == savedPeripheralUUID {
                peripheralMap[peripheral.identifier] = peripheral
                appendLog(.info, summary: "发现系统已连接漫步者设备", hex: pName)
                connect(to: peripheral)
                return
            }
        }

        // 3. Fall back to BLE advertising scan for "EDIFIER BLE" / "W820NB"
        if autoConnectEnabled {
            startScan(includeAllDevices: false, duration: 12)
        }
    }

    func startScan(includeAllDevices: Bool = false, duration: TimeInterval = 15) {
        guard centralManager.state == .poweredOn else { return }
        self.includeAllDevicesInScan = includeAllDevices
        scanStopWorkItem?.cancel()

        if !connectionState.isConnected {
            connectionState = .scanning
        }

        // Refresh already-connected peripherals into list as well
        let serviceUUIDs = EdifierProtocol.knownServiceUUIDStrings.map { CBUUID(string: $0) }
        for peripheral in centralManager.retrieveConnectedPeripherals(withServices: serviceUUIDs) {
            registerDiscoveredPeripheral(peripheral, advertisementData: [:], rssi: -55)
        }

        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        appendLog(.info, summary: includeAllDevices ? "开始全量 BLE 扫描" : "开始扫描漫步者 BLE 服务", hex: "")

        let stopItem = DispatchWorkItem { [weak self] in
            self?.stopScan()
        }
        scanStopWorkItem = stopItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: stopItem)
    }

    func stopScan() {
        scanStopWorkItem?.cancel()
        scanStopWorkItem = nil
        if centralManager.isScanning {
            centralManager.stopScan()
        }
        if case .scanning = connectionState {
            connectionState = activePeripheral?.state == .connected
                ? .connected(activePeripheral?.name ?? "EDIFIER W820NB")
                : .disconnected
        }
    }

    func connect(deviceID: UUID) {
        if let peripheral = peripheralMap[deviceID] {
            connect(to: peripheral)
        } else {
            let retrieved = centralManager.retrievePeripherals(withIdentifiers: [deviceID])
            if let peripheral = retrieved.first {
                peripheralMap[deviceID] = peripheral
                connect(to: peripheral)
            }
        }
    }

    func connect(to peripheral: CBPeripheral) {
        stopScan()
        activePeripheral = peripheral
        peripheral.delegate = self
        let displayName = peripheral.name ?? savedPeripheralName ?? "EDIFIER BLE"
        if !connectionState.isConnected {
            connectionState = .connecting(displayName)
        }
        centralManager.connect(
            peripheral,
            options: [
                CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
            ]
        )
    }

    func disconnectCurrentDevice(clearSavedBinding: Bool = false) {
        pendingPowerOffRequested = false
        pendingPowerOffWorkItem?.cancel()
        if clearSavedBinding {
            UserDefaults.standard.removeObject(forKey: Keys.savedPeripheralUUID)
            UserDefaults.standard.removeObject(forKey: Keys.savedPeripheralName)
        }
        if let peripheral = activePeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
        resetActiveGATTState()
        connectionState = .disconnected
    }

    // MARK: - High-Level Edifier Commands

    /// Sends 0xCE Power Off immediately, or auto-reconnects and sends within a 22s window if BLE slept.
    func executePowerOff(completion: ((Bool) -> Void)? = nil) {
        if let completion = completion {
            self.onPowerOffCommandSent = completion
        }

        if isCommandChannelReady {
            sendPowerOffFramesNow()
            return
        }

        // BLE link slept while idle -> wake & reconnect immediately
        pendingPowerOffRequested = true
        appendLog(.info, summary: "关机触发时 BLE 未就绪，正在唤醒重连并补发 0xCE...", hex: "AA 01 CE 21 92")
        attemptAutoReconnect()
        startScan(includeAllDevices: false, duration: 18)

        pendingPowerOffWorkItem?.cancel()
        let timeoutWork = DispatchWorkItem { [weak self] in
            guard let self = self, self.pendingPowerOffRequested else { return }
            self.pendingPowerOffRequested = false
            self.appendLog(.info, summary: "重连超时，未能送达 0xCE 关机指令", hex: "")
            self.onPowerOffCommandSent?(false)
            self.onPowerOffCommandSent = nil
        }
        pendingPowerOffWorkItem = timeoutWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 22.0, execute: timeoutWork)
    }

    private func sendPowerOffFramesNow() {
        pendingPowerOffRequested = false
        pendingPowerOffWorkItem?.cancel()

        let packet = EdifierProtocol.powerOffPacket
        writeFramedData(packet, label: "立即关机 (0xCE)")

        // Send a second confirmation packet 650ms later if still connected in case of RF loss
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            guard let self = self, self.isCommandChannelReady else { return }
            self.writeFramedData(packet, label: "关机确认重发 (0xCE)")
        }

        onPowerOffCommandSent?(true)
        onPowerOffCommandSent = nil
    }

    func refreshAllDeviceStates() {
        guard isCommandChannelReady else { return }
        let queries: [(Data, String)] = [
            (EdifierProtocol.queryBatteryPacket, "查询电量 (0xD0)"),
            (EdifierProtocol.queryNoiseModePacket, "查询降噪状态 (0xCC)"),
            (EdifierProtocol.queryGameModePacket, "查询游戏模式 (0x08)"),
            (EdifierProtocol.queryFirmwarePacket, "查询固件版本 (0xC6)"),
            (EdifierProtocol.queryMACAddressPacket, "查询蓝牙 MAC (0xC8)"),
            (EdifierProtocol.queryDeviceNamePacket, "查询耳机名称 (0xC9)"),
            (EdifierProtocol.queryHardwareShutdownTimerPacket, "查询硬件定时 (0xD3)")
        ]

        for (index, item) in queries.enumerated() {
            let delay = Double(index) * 0.16 // 160ms spacing per mEDIFIER BaseDevice::readSettings()
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self, self.isCommandChannelReady else { return }
                self.writeFramedData(item.0, label: item.1)
            }
        }
    }

    func queryBatteryHeartbeat() {
        guard isCommandChannelReady else {
            if autoConnectEnabled {
                attemptAutoReconnect()
            }
            return
        }
        writeFramedData(EdifierProtocol.queryBatteryPacket, label: "后台心跳 · 电量同步 (0xD0)")
    }

    func setNoiseMode(_ mode: EdifierNoiseMode) {
        noiseMode = mode
        let packet = EdifierProtocol.setNoiseModePacket(mode, ambientLevel: mode == .ambientSound ? ambientLevel : nil)
        writeFramedData(packet, label: "切换\(mode.title) (0xC1)")
    }

    func setGameMode(_ enabled: Bool) {
        isGameModeOn = enabled
        let packet = EdifierProtocol.setGameModePacket(enabled: enabled)
        writeFramedData(packet, label: enabled ? "开启游戏低延迟 (0x09)" : "关闭游戏低延迟 (0x09)")
    }

    func syncHardwareShutdownTimer(minutes: Int?) {
        guard isCommandChannelReady else { return }
        if let mins = minutes, mins > 0 {
            let packet = EdifierProtocol.setHardwareShutdownTimerPacket(minutes: mins)
            writeFramedData(packet, label: "写入硬件定时 \(mins)m (0xD1)")
        } else {
            let packet = EdifierProtocol.disableHardwareShutdownTimerPacket
            writeFramedData(packet, label: "取消硬件定时 (0xD2)")
        }
    }

    /// Allows sending custom hex command from the built-in mEDIFIER protocol console.
    func sendCustomHex(_ hex: String, rawPacket: Bool) -> Bool {
        guard let bytesData = EdifierProtocol.data(fromHex: hex), isCommandChannelReady else {
            return false
        }
        let packet = rawPacket ? bytesData : EdifierProtocol.buildPacket(commandAndPayload: [UInt8](bytesData))
        writeFramedData(packet, label: rawPacket ? "自定义原始帧" : "自定义指令")
        return true
    }

    func clearLogs() {
        packetLogs.removeAll()
    }

    // MARK: - Low-Level BLE Write & Helpers

    private func writeFramedData(_ data: Data, label: String) {
        guard let peripheral = activePeripheral,
              peripheral.state == .connected,
              let txChar = txCharacteristic else {
            appendLog(.info, summary: "发送失败（未就绪）: \(label)", hex: EdifierProtocol.hexString(data))
            return
        }

        let writeType: CBCharacteristicWriteType = txChar.properties.contains(.write) ? .withResponse : .withoutResponse
        appendLog(.tx, summary: label, hex: EdifierProtocol.hexString(data))

        let allBytes = [UInt8](data)
        var offset = 0
        var chunkIndex = 0
        while offset < allBytes.count {
            let end = min(offset + maxPacketChunkLength, allBytes.count)
            let slice = Data(allBytes[offset..<end])
            let delay = Double(chunkIndex) * chunkDelayInterval
            if delay == 0 {
                peripheral.writeValue(slice, for: txChar, type: writeType)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    if peripheral.state == .connected {
                        peripheral.writeValue(slice, for: txChar, type: writeType)
                    }
                }
            }
            offset = end
            chunkIndex += 1
        }
    }

    private func resetActiveGATTState() {
        rxCharacteristic = nil
        txCharacteristic = nil
        rxBuffer.removeAll()
    }

    private func appendLog(_ direction: PacketLogItem.Direction, summary: String, hex: String) {
        let entry = PacketLogItem(timestamp: Date(), direction: direction, summary: summary, hexPayload: hex)
        packetLogs.insert(entry, at: 0)
        if packetLogs.count > 120 {
            packetLogs.removeLast(packetLogs.count - 120)
        }
    }

    static func isEdifierName(_ name: String) -> Bool {
        let upper = name.uppercased()
        return upper.contains("EDIFIER") || upper.contains("W820") || upper.contains("漫步者")
    }

    private static func isEdifierServiceUUID(_ uuid: CBUUID) -> Bool {
        let upper = uuid.uuidString.uppercased()
        if upper == EdifierProtocol.legacyServiceUUID || upper == "1000" {
            return true
        }
        return upper.contains(EdifierProtocol.serviceSuffix)
    }

    private func registerDiscoveredPeripheral(_ peripheral: CBPeripheral, advertisementData: [String: Any], rssi: Int) {
        peripheralMap[peripheral.identifier] = peripheral

        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let rawName = advName ?? peripheral.name ?? ""
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let serviceStrings = serviceUUIDs.map { $0.uuidString.uppercased() }

        var hasEdifierMfgID = false
        if let mfgData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data {
            let mfgBytes = [UInt8](mfgData)
            if mfgBytes.count >= 2 {
                // Bluetooth SIG Company ID for Edifier International Limited: 0x07E0 (Little-Endian E0 07)
                let companyID = UInt16(mfgBytes[0]) | (UInt16(mfgBytes[1]) << 8)
                if companyID == 0x07E0 {
                    hasEdifierMfgID = true
                }
            }
        }

        let matchesService = serviceUUIDs.contains(where: { Self.isEdifierServiceUUID($0) })
        let isCandidate = Self.isEdifierName(rawName) || matchesService || hasEdifierMfgID || (peripheral.identifier == savedPeripheralUUID)

        guard isCandidate || (includeAllDevicesInScan && !rawName.isEmpty) else {
            return
        }

        let displayName = rawName.isEmpty ? (isCandidate ? "EDIFIER BLE (\(peripheral.identifier.uuidString.prefix(4)))" : "未知 BLE 设备") : rawName
        let item = DiscoveredBLEDevice(
            id: peripheral.identifier,
            name: displayName,
            rssi: rssi == 127 ? -65 : rssi,
            isEdifierCandidate: isCandidate,
            advertisedServices: serviceStrings,
            lastSeen: Date()
        )

        if let idx = discoveredDevices.firstIndex(where: { $0.id == item.id }) {
            discoveredDevices[idx] = item
        } else {
            discoveredDevices.append(item)
        }

        discoveredDevices.sort { lhs, rhs in
            if lhs.isEdifierCandidate != rhs.isEdifierCandidate {
                return lhs.isEdifierCandidate && !rhs.isEdifierCandidate
            }
            return lhs.rssi > rhs.rssi
        }

        // Auto-connect if requested (either pending power-off, saved UUID match, or unambiguous strong Edifier signal)
        if !connectionState.isConnected, activePeripheral?.state != .connecting {
            if peripheral.identifier == savedPeripheralUUID {
                connect(to: peripheral)
            } else if (autoConnectEnabled || pendingPowerOffRequested) && isCandidate && item.rssi >= -82 {
                if savedPeripheralUUID == nil || pendingPowerOffRequested {
                    appendLog(.info, summary: "自动匹配漫步者耳机: \(displayName)", hex: "RSSI \(item.rssi) dBm")
                    connect(to: peripheral)
                }
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate & CBPeripheralDelegate

extension EdifierBLEManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let restoredPeripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
           let peripheral = restoredPeripherals.first {
            peripheralMap[peripheral.identifier] = peripheral
            activePeripheral = peripheral
            peripheral.delegate = self
            appendLog(.info, summary: "CoreBluetooth 后台状态恢复成功", hex: peripheral.name ?? peripheral.identifier.uuidString)
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if let peripheral = activePeripheral, peripheral.state == .connected {
                connectionState = .connected(peripheral.name ?? savedPeripheralName ?? "EDIFIER W820NB")
                peripheral.discoverServices(nil)
            } else {
                connectionState = .disconnected
                attemptAutoReconnect()
            }
        case .poweredOff:
            resetActiveGATTState()
            connectionState = .bluetoothOff
        case .unauthorized:
            resetActiveGATTState()
            connectionState = .unauthorized
        default:
            connectionState = .disconnected
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        registerDiscoveredPeripheral(peripheral, advertisementData: advertisementData, rssi: RSSI.intValue)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let name = peripheral.name ?? savedPeripheralName ?? "EDIFIER W820NB"
        connectionState = .connected(name)
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Keys.savedPeripheralUUID)
        if let pName = peripheral.name, !pName.isEmpty {
            UserDefaults.standard.set(pName, forKey: Keys.savedPeripheralName)
        }
        appendLog(.info, summary: "BLE 已建立连接，正在发现 GATT 服务...", hex: name)
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        resetActiveGATTState()
        connectionState = .disconnected
        appendLog(.info, summary: "BLE 连接失败", hex: error?.localizedDescription ?? "")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        resetActiveGATTState()
        connectionState = .disconnected
        appendLog(.info, summary: "耳机 BLE 已断开", hex: error?.localizedDescription ?? "正常关机或超出距离")

        // Register passive background connect request so iPadOS automatically reconnects next time W820NB turns on
        if autoConnectEnabled, central.state == .poweredOn {
            central.connect(
                peripheral,
                options: [
                    CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                    CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
                ]
            )
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services where Self.isEdifierServiceUUID(service.uuid) {
            let uuidStr = service.uuid.uuidString.uppercased()
            detectedModel = EdifierModelProfile.from(serviceUUID: uuidStr)
            appendLog(.info, summary: "识别到设备服务: \(detectedModel.displayName)", hex: uuidStr)
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }

        var matchedRx: CBCharacteristic?
        var matchedTx: CBCharacteristic?

        // 1. Exact mEDIFIER CommBLE::onServiceDetailDiscovered matching rules
        for ch in chars {
            let uuidStr = ch.uuid.uuidString.uppercased()
            let canNotify = ch.properties.contains(.notify) || ch.properties.contains(.indicate)
            let canWrite = ch.properties.contains(.write) || ch.properties.contains(.writeWithoutResponse)

            if matchedRx == nil && canNotify && (
                EdifierProtocol.specialRxUUIDs.contains(uuidStr) ||
                (uuidStr.contains("2-1A48-11E9-AB14-D663BD873D93") && !EdifierProtocol.specialTxUUIDs.contains(uuidStr))
            ) {
                matchedRx = ch
            }

            if matchedTx == nil && canWrite && (
                EdifierProtocol.specialTxUUIDs.contains(uuidStr) ||
                (uuidStr.contains("3-1A48-11E9-AB14-D663BD873D93") && !EdifierProtocol.specialRxUUIDs.contains(uuidStr))
            ) {
                matchedTx = ch
            }
        }

        // 2. Fallback within Edifier vendor service for future firmware revisions
        if matchedRx == nil {
            matchedRx = chars.first(where: { $0.properties.contains(.notify) || $0.properties.contains(.indicate) })
        }
        if matchedTx == nil {
            matchedTx = chars.first(where: { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) })
        }

        if let rx = matchedRx, let tx = matchedTx {
            self.rxCharacteristic = rx
            self.txCharacteristic = tx
            peripheral.setNotifyValue(true, for: rx)

            let finalName = headphoneCustomName ?? peripheral.name ?? detectedModel.displayName
            connectionState = .connected(finalName)
            appendLog(.info, summary: "GATT 读写通道就绪", hex: "TX:\(tx.uuid.uuidString.prefix(8)) RX:\(rx.uuid.uuidString.prefix(8))")

            if pendingPowerOffRequested {
                // Delay 180ms after CCCD notify enable to ensure headphone UART bridge is ready
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                    self?.sendPowerOffFramesNow()
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    self?.refreshAllDeviceStates()
                }
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let value = characteristic.value, !value.isEmpty else { return }
        appendLog(.rx, summary: "收到耳机响应", hex: EdifierProtocol.hexString(value))

        rxBuffer.append(value)
        let parsedFrames = EdifierProtocol.extractFrames(from: &rxBuffer)
        for frame in parsedFrames {
            applyParsedResponse(frame)
        }

        // Clean stale incomplete bytes after 500ms timeout (mirrors Comm::rxBufferCleanTask)
        rxCleanupWorkItem?.cancel()
        let cleanWork = DispatchWorkItem { [weak self] in
            self?.rxBuffer.removeAll()
        }
        rxCleanupWorkItem = cleanWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: cleanWork)
    }

    private func applyParsedResponse(_ response: EdifierParsedResponse) {
        switch response {
        case .batteryLevel(let pct):
            batteryPercent = pct
        case .noiseMode(let mode, let ambVol):
            noiseMode = mode
            ambientLevel = ambVol
        case .gameMode(let on):
            isGameModeOn = on
        case .firmwareVersion(let ver):
            firmwareVersion = ver
        case .macAddress(let mac):
            classicMACAddress = mac
        case .deviceName(let name):
            headphoneCustomName = name
            if connectionState.isConnected {
                connectionState = .connected(name)
            }
        case .shutdownTimerMinutes(let mins):
            hardwareTimerMinutes = mins
        case .shutdownTimerAck:
            break
        case .playbackState:
            break
        case .rawFrame:
            break
        }
    }
}
