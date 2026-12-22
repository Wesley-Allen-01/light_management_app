import Foundation

/// What the app needs to reach one bulb. The key is a secret, so this is only ever stored in the Keychain.
struct TuyaBulb: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    var address: String
    let localKey: String
}

extension TuyaBulb {
    enum ImportError: LocalizedError {
        case notASnapshot, noSupportedLights

        var errorDescription: String? {
            switch self {
            case .notASnapshot: String(localized: "This isn't a snapshot.json file from tinytuya.")
            case .noSupportedLights: String(localized: "This file has no lights this app can control.")
            }
        }
    }

    /// Reads the `snapshot.json` that `python -m tinytuya wizard` saves.
    /// `skipped` names the devices that aren't lights speaking protocol 3.5.
    static func bulbs(fromSnapshot data: Data) throws -> (bulbs: [TuyaBulb], skipped: [String]) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = root["devices"] as? [[String: Any]]
        else { throw ImportError.notASnapshot }

        var bulbs: [TuyaBulb] = []
        var skipped: [String] = []
        for device in devices {
            let name = device["name"] as? String ?? String(localized: "Unnamed")
            let status = (device["dps"] as? [String: Any])?["dps"] as? [String: Any]
            if let id = device["id"] as? String,
               let address = device["ip"] as? String, !address.isEmpty,
               let key = device["key"] as? String, key.utf8.count == 16,
               device["ver"].map({ "\($0)" }) == "3.5",
               status?[BulbStatus.power] != nil, status?[BulbStatus.mode] != nil {
                bulbs.append(TuyaBulb(id: id, name: name, address: address, localKey: key))
            } else {
                skipped.append(name)
            }
        }
        guard !bulbs.isEmpty else { throw ImportError.noSupportedLights }
        return (bulbs, skipped)
    }
}

/// Translates between a `Light` and the numbered data points a bulb uses.
enum BulbStatus {
    static let power = "20"
    static let mode = "21"
    private static let whiteBrightness = "22"
    private static let whiteTemperature = "23"
    private static let color = "24"

    /// The bulbs report 0 to 1000 and don't say what that is in kelvin. This is the usual range.
    private static let kelvinRange = 2700.0...6500.0

    /// Data points the bulb leaves out keep their value from `light`.
    static func update(_ light: inout Light, from points: [String: Any]) {
        light.isOn = points[power] as? Bool ?? light.isOn
        if points[mode] as? String == "colour", let hsv = (points[color] as? String).flatMap(parseHSV) {
            light.color = .color(hue: Double(hsv.hue) / 360, saturation: Double(hsv.saturation) / 1000)
            light.brightness = percent(hsv.value)
        } else {
            if let level = points[whiteBrightness] as? Int { light.brightness = percent(level) }
            if let temperature = points[whiteTemperature] as? Int {
                let span = kelvinRange.upperBound - kelvinRange.lowerBound
                light.color = .white(kelvin: Int((kelvinRange.lowerBound + Double(temperature) / 1000 * span).rounded()))
            }
        }
    }

    /// `light` is the light with `change` already applied. Bulbs keep separate brightness values for
    /// white and color, so a new color or brightness always sends the whole look.
    static func points(for change: LightChange, on light: Light) -> [String: Any] {
        var points: [String: Any] = [:]
        if let isOn = change.isOn { points[power] = isOn }
        guard change.brightness != nil || change.color != nil else { return points }

        let level = light.brightness * 10
        switch light.color {
        case let .white(kelvin):
            let span = kelvinRange.upperBound - kelvinRange.lowerBound
            let share = min(max((Double(kelvin) - kelvinRange.lowerBound) / span, 0), 1)
            points[mode] = "white"
            points[whiteBrightness] = level
            points[whiteTemperature] = Int((share * 1000).rounded())
        case let .color(hue, saturation):
            points[mode] = "colour"
            points[color] = String(
                format: "%04x%04x%04x", Int((hue * 360).rounded()), Int((saturation * 1000).rounded()), level
            )
        }
        return points
    }

    private static func percent(_ level: Int) -> Int {
        min(max(Int((Double(level) / 10).rounded()), 1), 100)
    }

    /// Twelve hex digits: four each for hue, saturation and value.
    private nonisolated static func parseHSV(_ text: String) -> (hue: Int, saturation: Int, value: Int)? {
        guard text.count == 12, let packed = Int(text, radix: 16) else { return nil }
        return (packed >> 32, packed >> 16 & 0xffff, packed & 0xffff)
    }
}
