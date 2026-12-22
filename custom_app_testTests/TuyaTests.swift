import CryptoKit
import Foundation
import Testing
@testable import custom_app_test

/// The hex messages were produced by tinytuya 1.22.0 with a made-up key.
@MainActor
struct TuyaTests {
    private let key = SymmetricKey(data: Data("0123456789abcdef".utf8))

    private func bytes(_ hex: String) -> Data {
        let digits = Array(hex)
        return Data(stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0...($0 + 1)]), radix: 16)! })
    }

    private func decode(_ hex: String, key: SymmetricKey) throws -> TuyaFrame {
        let data = bytes(hex)
        let header = data.prefix(TuyaFrame.headerLength)
        let body = data.dropFirst(TuyaFrame.headerLength)
        #expect(try TuyaFrame.bodyLength(header: header) == body.count)
        return try TuyaFrame.decode(header: header, body: body, key: key)
    }

    private let response = "0000669900000000000900000010000000336e6f6e63652d313262797465a2937321c6c6a33505ad2eba2a436f5c360976e1861213850162ff648d7d869da1d42466b85e6c00009966"

    @Test func encodesLikeTinytuya() throws {
        let nonce = try AES.GCM.Nonce(data: Data("nonce-12byte".utf8))
        let data = try TuyaFrame.encode(.query, payload: Data("{}".utf8), sequence: 7, key: key, nonce: nonce)
        #expect(data == bytes("00006699000000000007000000100000001e6e6f6e63652d313262797465d9ee9a38b7ce6986b934f7de88177ab02b9400009966"))
    }

    @Test func decodesAnAnswer() throws {
        let frame = try decode(response, key: key)
        #expect(frame.command == TuyaFrame.Command.query.rawValue)
        #expect(frame.payload == Data(#"{"dps":{"20":true}}"#.utf8))
    }

    @Test func rejectsTheWrongKeyAndRefusals() {
        #expect(throws: (any Error).self) {
            try decode(response, key: SymmetricKey(data: Data("another-key-1234".utf8)))
        }
        #expect(throws: TuyaError.refused) {
            try decode("000066990000000000090000000d000000206e6f6e63652d313262797465a293732018edcf48d6c8bef14c21d06444100da800009966", key: key)
        }
    }

    @Test func derivesTheSameSessionKeyAsTinytuya() throws {
        let session = try TuyaSession.sessionKey(localKey: key, ourNonce: Data(0..<16), theirNonce: Data(100..<116))
        #expect(session.withUnsafeBytes { Data($0) } == bytes("995ba0797218575a8c42637ebce7cc51"))
    }

    private func light(_ color: LightColor, brightness: Int = 50) -> Light {
        Light(id: "a", name: "a", isOn: false, brightness: brightness, color: color)
    }

    @Test func readsWhiteAndColor() {
        var bulb = light(.white(kelvin: 4000))
        BulbStatus.update(&bulb, from: ["20": true, "21": "white", "22": 178, "23": 0, "24": "002503e8000a"])
        #expect(bulb.isOn)
        #expect(bulb.brightness == 18)
        #expect(bulb.color == .white(kelvin: 2700))

        BulbStatus.update(&bulb, from: ["21": "colour", "24": "00b403e801f4"])
        #expect(bulb.isOn)
        #expect(bulb.brightness == 50)
        #expect(bulb.color == .color(hue: 0.5, saturation: 1))
    }

    @Test func switchingSendsOnlyPower() {
        let points = BulbStatus.points(for: LightChange(isOn: true), on: light(.white(kelvin: 2700)))
        #expect(points.keys.sorted() == ["20"])
    }

    @Test func dimmingKeepsTheColor() {
        let points = BulbStatus.points(
            for: LightChange(brightness: 1), on: light(.color(hue: 0.5, saturation: 1), brightness: 1)
        )
        #expect(points["21"] as? String == "colour")
        #expect(points["24"] as? String == "00b403e8000a")
        #expect(points["22"] == nil)
    }

    @Test func switchingToWhiteKeepsTheBrightness() {
        let white = LightColor.white(kelvin: 6500)
        let points = BulbStatus.points(for: LightChange(color: white), on: light(white, brightness: 30))
        #expect(points["21"] as? String == "white")
        #expect(points["22"] as? Int == 300)
        #expect(points["23"] as? Int == 1000)
    }

    @Test func importsOnlySupportedLights() throws {
        let snapshot = """
        {"timestamp": 1.5, "devices": [
          {"id": "1", "name": "Lamp", "ip": "192.168.1.20", "key": "0123456789abcdef", "ver": "3.5",
           "dps": {"dps": {"20": true, "21": "white"}}},
          {"id": "2", "name": "Plug", "ip": "192.168.1.21", "key": "0123456789abcdef", "ver": "3.5",
           "dps": {"dps": {"1": true}}},
          {"id": "3", "name": "Old Lamp", "ip": "192.168.1.22", "key": "0123456789abcdef", "ver": "3.3",
           "dps": {"dps": {"20": true, "21": "white"}}}
        ]}
        """
        let (bulbs, skipped) = try TuyaBulb.bulbs(fromSnapshot: Data(snapshot.utf8))
        #expect(bulbs == [TuyaBulb(id: "1", name: "Lamp", address: "192.168.1.20", localKey: "0123456789abcdef")])
        #expect(skipped == ["Plug", "Old Lamp"])
        #expect(throws: TuyaBulb.ImportError.self) { try TuyaBulb.bulbs(fromSnapshot: Data("[]".utf8)) }
    }

    @Test func searchesTheSameNetwork() {
        let addresses = BulbFinder.neighbors(of: "192.168.1.20")
        #expect(addresses.count == 253)
        #expect(addresses.first == "192.168.1.1")
        #expect(!addresses.contains("192.168.1.20"))
    }
}
