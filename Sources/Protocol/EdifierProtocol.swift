//
//  EdifierProtocol.swift
//  W820NBPowerOff
//
//  Implements the Edifier BLE/SPP command framing and checksum protocol
//  referenced from https://github.com/wh201906/mEDIFIER
//
//  Packet Layout (Host -> Headphones):
//  [0xAA] [LEN] [CMD] [DATA...] [CRC_HI] [CRC_LO]
//  where LEN = 1 + DATA.count
//  and CRC = 0x2019 + sum(all preceding bytes), encoded Big-Endian.
//

import Foundation

enum EdifierNoiseMode: UInt8, CaseIterable, Identifiable {
    case normal = 0x01
    case ancReduction = 0x02
    case ambientSound = 0x03

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .normal: return "标准模式"
        case .ancReduction: return "深度降噪"
        case .ambientSound: return "环境通透"
        }
    }

    var iconName: String {
        switch self {
        case .normal: return "headphones"
        case .ancReduction: return "waveform.circle.fill"
        case .ambientSound: return "ear"
        }
    }
}

enum EdifierModelProfile: String, CaseIterable {
    case w820nb = "48093801-1A48-11E9-AB14-D663BD873D93"
    case w820nbDoubleGold = "48097901-1A48-11E9-AB14-D663BD873D93"
    case w200btPlus = "48092801-1A48-11E9-AB14-D663BD873D93"
    case w800k = "00001000-0000-1000-8991-00805F9B34FB"
    case genericEdifier = "GENERIC"

    var displayName: String {
        switch self {
        case .w820nb: return "EDIFIER W820NB"
        case .w820nbDoubleGold: return "EDIFIER W820NB 双金标版"
        case .w200btPlus: return "EDIFIER W200BT Plus"
        case .w800k: return "EDIFIER W800 Series"
        case .genericEdifier: return "漫步者蓝牙耳机 (BLE)"
        }
    }

    static func from(serviceUUID: String) -> EdifierModelProfile {
        let upper = serviceUUID.uppercased()
        for profile in EdifierModelProfile.allCases where profile.rawValue == upper {
            return profile
        }
        return .genericEdifier
    }
}

enum EdifierParsedResponse: Equatable {
    case batteryLevel(Int)                                // 0xD0: 0...100%
    case noiseMode(EdifierNoiseMode, ambientVolume: Int)  // 0xCC / 0xC1
    case gameMode(Bool)                                   // 0x08 / 0x09
    case firmwareVersion(String)                          // 0xC6: x.y.z
    case macAddress(String)                               // 0xC8: XX:XX:XX:XX:XX:XX
    case deviceName(String)                               // 0xC9: UTF-8 string
    case shutdownTimerMinutes(Int?)                       // 0xD3: nil = disabled, >0 = minutes
    case shutdownTimerAck(Bool)                           // 0xD1 / 0xD2 CC response
    case playbackState(UInt8)                             // 0xC3: headphone A2DP playback state
    case rawFrame(head: UInt8, cmd: UInt8, payload: Data)
}

enum EdifierProtocol {
    static let requestHeader: UInt8 = 0xAA
    static let responseHeaderBB: UInt8 = 0xBB
    static let responseHeaderCC: UInt8 = 0xCC
    static let checksumMagic: UInt16 = 0x2019 // 8217 in mEDIFIER/Qt/comms/comm.cpp

    /// Known Edifier BLE GATT UUID constants from mEDIFIER/Qt/comms/commble.cpp & deviceinfo.json
    static let serviceSuffix = "-1A48-11E9-AB14-D663BD873D93"
    static let legacyServiceUUID = "00001000-0000-1000-8991-00805F9B34FB"

    static let knownServiceUUIDStrings: [String] = [
        "48093801-1A48-11E9-AB14-D663BD873D93", // W820NB
        "48097901-1A48-11E9-AB14-D663BD873D93", // W820NB Double Gold
        "48090000-1A48-11E9-AB14-D663BD873D93", // Generic Edifier Connect service
        "48092801-1A48-11E9-AB14-D663BD873D93", // W200BT Plus
        "00001000-0000-1000-8991-00805F9B34FB"  // Legacy Edifier BLE
    ]

    static let specialRxUUIDs: Set<String> = [
        "00001000-0000-1000-8992-00805F9B34FB",
        "48090001-1A48-11E9-AB14-D663BD873D93"
    ]

    static let specialTxUUIDs: Set<String> = [
        "00001000-0000-1000-8993-00805F9B34FB",
        "48090002-1A48-11E9-AB14-D663BD873D93"
    ]

    // MARK: - Packet Encoding

    /// Builds a complete framed Edifier BLE command packet with 0xAA header, length, and Big-Endian 0x2019 checksum.
    static func buildPacket(commandAndPayload: [UInt8]) -> Data {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(commandAndPayload.count + 4)
        bytes.append(requestHeader)
        bytes.append(UInt8(clamping: commandAndPayload.count))
        bytes.append(contentsOf: commandAndPayload)

        let crc = computeChecksum(bytes)
        bytes.append(UInt8((crc >> 8) & 0xFF))
        bytes.append(UInt8(crc & 0xFF))
        return Data(bytes)
    }

    static func computeChecksum(_ data: [UInt8]) -> UInt16 {
        var sum: UInt16 = checksumMagic
        for byte in data {
            sum = sum &+ UInt16(byte)
        }
        return sum
    }

    static func computeChecksum(_ data: Data) -> UInt16 {
        var sum: UInt16 = checksumMagic
        for byte in data {
            sum = sum &+ UInt16(byte)
        }
        return sum
    }

    // MARK: - Standard W820NB Commands (Verified against mEDIFIER)

    /// Power Off Immediately: CMD 0xCE -> AA 01 CE 21 92
    static var powerOffPacket: Data {
        buildPacket(commandAndPayload: [0xCE])
    }

    /// Disconnect Bluetooth Audio: CMD 0xCD -> AA 01 CD 21 91
    static var disconnectBluetoothPacket: Data {
        buildPacket(commandAndPayload: [0xCD])
    }

    /// Enter Re-Pairing State: CMD 0xCF -> AA 01 CF 21 93
    static var enterPairingPacket: Data {
        buildPacket(commandAndPayload: [0xCF])
    }

    /// Query Battery Percentage: CMD 0xD0 -> AA 01 D0 21 94
    static var queryBatteryPacket: Data {
        buildPacket(commandAndPayload: [0xD0])
    }

    /// Query ANC / Ambient Sound Mode: CMD 0xCC -> AA 01 CC 21 90
    static var queryNoiseModePacket: Data {
        buildPacket(commandAndPayload: [0xCC])
    }

    /// Set ANC / Ambient Sound Mode: CMD 0xC1 + mode (01 Normal, 02 ANC, 03 Ambient)
    static func setNoiseModePacket(_ mode: EdifierNoiseMode, ambientLevel: Int? = nil) -> Data {
        if mode == .ambientSound, let level = ambientLevel {
            let clamped = max(-3, min(3, level))
            return buildPacket(commandAndPayload: [0xC1, 0x03, UInt8(6 + clamped)])
        }
        return buildPacket(commandAndPayload: [0xC1, mode.rawValue])
    }

    /// Query Game Mode: CMD 0x08 -> AA 01 08 20 CC
    static var queryGameModePacket: Data {
        buildPacket(commandAndPayload: [0x08])
    }

    /// Set Game Mode: CMD 0x09 + (01 On / 00 Off)
    static func setGameModePacket(enabled: Bool) -> Data {
        buildPacket(commandAndPayload: [0x09, enabled ? 0x01 : 0x00])
    }

    /// Query Firmware Version: CMD 0xC6 -> AA 01 C6 21 8A
    static var queryFirmwarePacket: Data {
        buildPacket(commandAndPayload: [0xC6])
    }

    /// Query Classic Bluetooth MAC Address: CMD 0xC8 -> AA 01 C8 21 8C
    static var queryMACAddressPacket: Data {
        buildPacket(commandAndPayload: [0xC8])
    }

    /// Query Device Name: CMD 0xC9 -> AA 01 C9 21 8D
    static var queryDeviceNamePacket: Data {
        buildPacket(commandAndPayload: [0xC9])
    }

    /// Query Headphone Playback State: CMD 0xC3 -> AA 01 C3 21 87
    static var queryPlaybackStatePacket: Data {
        buildPacket(commandAndPayload: [0xC3])
    }

    /// Set Hardware Shutdown Timer on Headphones: CMD 0xD1 + 16-bit Big-Endian minutes
    /// e.g. 5 min -> AA 03 D1 00 05 21 9C
    static func setHardwareShutdownTimerPacket(minutes: Int) -> Data {
        let clamped = UInt16(max(1, min(1440, minutes)))
        let hi = UInt8((clamped >> 8) & 0xFF)
        let lo = UInt8(clamped & 0xFF)
        return buildPacket(commandAndPayload: [0xD1, hi, lo])
    }

    /// Disable Hardware Shutdown Timer on Headphones: CMD 0xD2 -> AA 01 D2 21 96
    static var disableHardwareShutdownTimerPacket: Data {
        buildPacket(commandAndPayload: [0xD2])
    }

    /// Query Hardware Shutdown Timer on Headphones: CMD 0xD3 -> AA 01 D3 21 97
    static var queryHardwareShutdownTimerPacket: Data {
        buildPacket(commandAndPayload: [0xD3])
    }

    // MARK: - Stream Frame Extraction & Response Parsing

    /// Extracts valid checksum-verified frames from a mutable receive buffer (mirroring Comm::handlePackets in mEDIFIER).
    static func extractFrames(from buffer: inout Data) -> [EdifierParsedResponse] {
        var results: [EdifierParsedResponse] = []
        var bytes = [UInt8](buffer)

        while !bytes.isEmpty {
            let head = bytes[0]
            guard head == responseHeaderBB || head == responseHeaderCC else {
                // Drop unexpected leading byte until a valid 0xBB / 0xCC frame header
                bytes.removeFirst()
                continue
            }

            guard bytes.count >= 2 else {
                break // Wait for length byte
            }

            let lengthByte = Int(bytes[1])
            let totalFrameLength = lengthByte + 4 // [HEAD][LEN][CMD+DATA (lengthByte)][CRC_HI][CRC_LO]
            if lengthByte < 1 || lengthByte > 128 {
                bytes.removeFirst()
                continue
            }

            guard bytes.count >= totalFrameLength else {
                break // Incomplete frame; wait for next BLE notification chunk
            }

            let frame = Array(bytes[0..<totalFrameLength])
            bytes.removeFirst(totalFrameLength)

            let body = Array(frame[0..<(totalFrameLength - 2)])
            let expectedCRC = computeChecksum(body)
            let receivedCRC = (UInt16(frame[totalFrameLength - 2]) << 8) | UInt16(frame[totalFrameLength - 1])

            guard expectedCRC == receivedCRC, body.count >= 3 else {
                continue
            }

            if let parsed = parseVerifiedBody(Data(body)) {
                results.append(parsed)
            }
        }

        buffer = Data(bytes)
        return results
    }

    private static func parseVerifiedBody(_ body: Data) -> EdifierParsedResponse? {
        let bytes = [UInt8](body)
        guard bytes.count >= 3 else { return nil }
        let head = bytes[0]
        let len = Int(bytes[1])
        let cmd = bytes[2]
        let payload = bytes.count > 3 ? Array(bytes[3...]) : []

        if head == responseHeaderBB {
            switch cmd {
            case 0xD0 where payload.count >= 1:
                return .batteryLevel(min(100, max(0, Int(payload[0]))))

            case 0xCC where payload.count >= 2, 0xC1 where payload.count >= 2:
                if let mode = EdifierNoiseMode(rawValue: payload[0]) {
                    let ambVol = Int(payload[1]) - 6
                    return .noiseMode(mode, ambientVolume: ambVol)
                }

            case 0x08 where payload.count >= 1, 0x09 where payload.count >= 1:
                return .gameMode(payload[0] == 0x01)

            case 0xC6 where payload.count >= 3:
                let version = payload.prefix(3).map { String(format: "%d", $0) }.joined(separator: ".")
                return .firmwareVersion(version)

            case 0xC8 where payload.count >= 6:
                let mac = payload.prefix(6).map { String(format: "%02X", $0) }.joined(separator: ":")
                return .macAddress(mac)

            case 0xC9 where !payload.isEmpty:
                if let name = String(bytes: payload, encoding: .utf8)?
                    .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines)),
                   !name.isEmpty {
                    return .deviceName(name)
                }

            case 0xD3:
                if len == 2, payload.count >= 1, payload[0] == 0x00 {
                    return .shutdownTimerMinutes(nil)
                } else if payload.count >= 2 {
                    let mins = (Int(payload[0]) << 8) | Int(payload[1])
                    return .shutdownTimerMinutes(mins > 0 ? mins : nil)
                }

            case 0xC3 where payload.count >= 1:
                return .playbackState(payload[0])

            default:
                break
            }
        } else if head == responseHeaderCC {
            if (cmd == 0xD1 || cmd == 0xD2), let first = payload.first {
                return .shutdownTimerAck(first == 0x01)
            }
        }

        return .rawFrame(head: head, cmd: cmd, payload: Data(payload))
    }

    // MARK: - Hex Helpers

    static func hexString(_ data: Data, separator: String = " ") -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: separator)
    }

    static func data(fromHex hex: String) -> Data? {
        let cleaned = hex.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "0x", with: "")
            .replacingOccurrences(of: "0X", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count % 2 == 0 else { return nil }

        var bytes: [UInt8] = []
        bytes.reserveCapacity(cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let nextIndex = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<nextIndex], radix: 16) else {
                return nil
            }
            bytes.append(byte)
            index = nextIndex
        }
        return Data(bytes)
    }
}
