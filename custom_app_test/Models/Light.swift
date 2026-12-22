import Foundation

/// The color a light is showing. Bulbs run either their white LEDs or their color LEDs, never a mix.
enum LightColor: Hashable {
    /// White light, in kelvin. Lower is warmer.
    case white(kelvin: Int)
    /// `hue` and `saturation` both run from 0 to 1.
    case color(hue: Double, saturation: Double)
}

struct Light: Identifiable, Hashable {
    let id: String
    var name: String
    var isOn: Bool
    /// Percent, 1 to 100. A light that is off keeps its last brightness.
    var brightness: Int
    var color: LightColor
    var isReachable = true
}

struct LightGroup: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var lightIDs: [Light.ID]
}

/// A partial update. Fields left `nil` stay as they are on the light.
struct LightChange: Hashable {
    var isOn: Bool?
    var brightness: Int?
    var color: LightColor?

    /// Adds a newer change on top of this one.
    mutating func merge(_ newer: LightChange) {
        isOn = newer.isOn ?? isOn
        brightness = newer.brightness ?? brightness
        color = newer.color ?? color
    }
}

extension Light {
    mutating func apply(_ change: LightChange) {
        isOn = change.isOn ?? isOn
        brightness = change.brightness ?? brightness
        color = change.color ?? color
    }
}
