import SwiftUI

extension LightColor {
    /// An on-screen stand-in for the light's color. Whites are exaggerated so warm and cool look different.
    var displayColor: Color {
        switch self {
        case let .color(hue, saturation):
            return Color(hue: hue, saturation: saturation, brightness: 1)
        case let .white(kelvin):
            // Passes through a clear cream, because blending warm straight into cool gives a muddy gray.
            let warm: RGB = (red: 1, green: 0.76, blue: 0.42)
            let neutral: RGB = (red: 1, green: 0.92, blue: 0.66)
            let cool: RGB = (red: 0.8, green: 0.9, blue: 1)
            return kelvin < 5000
                ? blend(warm, neutral, Double(kelvin - 2700) / (5000 - 2700))
                : blend(neutral, cool, Double(kelvin - 5000) / (6500 - 5000))
        }
    }

    private typealias RGB = (red: Double, green: Double, blue: Double)

    private func blend(_ start: RGB, _ end: RGB, _ amount: Double) -> Color {
        let amount = min(max(amount, 0), 1)
        return Color(
            red: start.red + (end.red - start.red) * amount,
            green: start.green + (end.green - start.green) * amount,
            blue: start.blue + (end.blue - start.blue) * amount
        )
    }
}
