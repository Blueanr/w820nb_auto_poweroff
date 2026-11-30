//
//  verify_protocol.swift
//  Self-contained protocol verification test run in CI against mEDIFIER known byte vectors.
//

import Foundation

func verifyEqual(_ actual: String, _ expected: String, _ label: String) {
    guard actual == expected else {
        fputs("❌ Protocol test failed [\(label)]: expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
    print("✅ [\(label)] \(actual)")
}

// Known good hex vectors from https://github.com/wh201906/mEDIFIER/blob/master/doc/KnownCommands/W820NB_Double_Gold.txt
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.powerOffPacket, separator: ""), "AA01CE2192", "Power Off 0xCE")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.disconnectBluetoothPacket, separator: ""), "AA01CD2191", "Disconnect 0xCD")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.queryBatteryPacket, separator: ""), "AA01D02194", "Battery Get 0xD0")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.queryNoiseModePacket, separator: ""), "AA01CC2190", "Noise Get 0xCC")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setNoiseModePacket(.normal), separator: ""), "AA02C1012187", "Noise Normal 0xC101")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setNoiseModePacket(.ancReduction), separator: ""), "AA02C1022188", "Noise ANC 0xC102")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setNoiseModePacket(.ambientSound), separator: ""), "AA02C1032189", "Noise Ambient 0xC103")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setGameModePacket(enabled: true), separator: ""), "AA02090120CF", "Game Mode ON 0x0901")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setGameModePacket(enabled: false), separator: ""), "AA02090020CE", "Game Mode OFF 0x0900")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.disableHardwareShutdownTimerPacket, separator: ""), "AA01D22196", "HW Timer Off 0xD2")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setHardwareShutdownTimerPacket(minutes: 5), separator: ""), "AA03D10005219C", "HW Timer 5m 0xD1")
verifyEqual(EdifierProtocol.hexString(EdifierProtocol.setHardwareShutdownTimerPacket(minutes: 180), separator: ""), "AA03D100B4224B", "HW Timer 3h 0xD1")

// Verify RX stream frame extraction (BB02D04D21F3 -> 77% battery + BB03CC020621AB -> ANC mode)
var stream = EdifierProtocol.data(fromHex: "FFBB02D04D21F3BB03CC020621AB")!
let parsed = EdifierProtocol.extractFrames(from: &stream)
guard parsed.count == 2,
      parsed[0] == .batteryLevel(77),
      parsed[1] == .noiseMode(.ancReduction, ambientVolume: 0) else {
    fputs("❌ Stream frame parser failed: \(parsed)\n", stderr)
    exit(1)
}
print("✅ [RX Frame Stream Parser] Battery 77% & ANC Mode verified")
