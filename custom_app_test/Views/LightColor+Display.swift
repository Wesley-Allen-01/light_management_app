import SwiftUI

extension LightColor {
    /// An on-screen stand-in for the light's color. Whites are exaggerated so warm and cool look different.
    var displayColor: Color {
        switch self {
        case let .color(hue, saturation):
            return Color(hue: hue, saturation: saturation, brightness: 1)
        case let .white(kelvin):
            let coolness = min(max(Double(kelvin - 2700) / (6500 - 2700), 0), 1)
            return Color(
                red: 1.0 - 0.2 * coolness,
                green: 0.76 + 0.14 * coolness,
                blue: 0.42 + 0.58 * coolness
            )
        }
    }
}
