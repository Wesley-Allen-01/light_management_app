import SwiftUI

/// Picks a color from a wheel, or one of four whites.
struct ColorSheet: View {
    let tile: LightTile
    let onPick: (LightColor) -> Void

    private let whites = [2700, 3500, 4500, 6500]

    var body: some View {
        VStack(spacing: 28) {
            Text(tile.name)
                .font(.headline)
            ColorWheel(color: tile.color, onPick: onPick)
                .frame(maxWidth: 280)
            HStack(spacing: 20) {
                ForEach(whites, id: \.self) { kelvin in
                    whiteButton(kelvin)
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .presentationDetents([.height(480)])
        .presentationDragIndicator(.visible)
    }

    private func whiteButton(_ kelvin: Int) -> some View {
        let white = LightColor.white(kelvin: kelvin)
        let isSelected = tile.color == white
        return Button { onPick(white) } label: {
            Circle()
                .fill(white.displayColor)
                .stroke(.primary.opacity(0.12))
                .frame(width: 44, height: 44)
                .padding(4)
                .overlay {
                    if isSelected { Circle().stroke(.primary, lineWidth: 2) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("White, \(kelvin) kelvin")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Hue runs around the wheel, and saturation runs from the center out.
private struct ColorWheel: View {
    let color: LightColor
    let onPick: (LightColor) -> Void

    var body: some View {
        GeometryReader { geometry in
            let radius = min(geometry.size.width, geometry.size.height) / 2
            ZStack {
                Circle().fill(AngularGradient(colors: Self.hues, center: .center))
                Circle().fill(RadialGradient(
                    colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: radius
                ))
                if case let .color(hue, saturation) = color {
                    Circle()
                        .fill(color.displayColor)
                        .stroke(.white, lineWidth: 3)
                        .shadow(radius: 3)
                        .frame(width: 32, height: 32)
                        .offset(
                            x: cos(hue * 2 * .pi) * saturation * radius,
                            y: sin(hue * 2 * .pi) * saturation * radius
                        )
                }
            }
            .contentShape(.circle)
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let x = value.location.x - radius
                let y = value.location.y - radius
                let angle = atan2(y, x) / (2 * .pi)
                onPick(.color(
                    hue: angle < 0 ? angle + 1 : angle,
                    saturation: min(hypot(x, y) / radius, 1)
                ))
            })
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityRepresentation {
            Slider(value: hue, in: 0...1) { Text("Color") }
        }
    }

    private static let hues = (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }

    private var hue: Binding<Double> {
        Binding(
            get: { if case let .color(hue, _) = color { hue } else { 0 } },
            set: { onPick(.color(hue: $0, saturation: 1)) }
        )
    }
}

#Preview {
    @Previewable @State var color = LightColor.color(hue: 0.6, saturation: 0.8)
    let light = Light(id: "1", name: "Desk", isOn: true, brightness: 80, color: color)
    ColorSheet(tile: LightTile(light: light, failed: false)) { color = $0 }
}
