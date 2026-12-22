import SwiftUI

/// One light or group. Tap to switch it, slide across to dim it, tap the dot to change its color.
struct LightTileView: View {
    let tile: LightTile
    let onToggle: () -> Void
    let onBrightness: (Int) -> Void
    let onColor: () -> Void

    @State private var width: CGFloat = 1
    @State private var brightnessAtDragStart = 0

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onToggle) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tile.name)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(tile.isOn ? .primary : .secondary)
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.leading, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Button(action: onColor) {
                Circle()
                    .fill(tile.color.displayColor.opacity(tile.isOn ? 1 : 0.35))
                    .stroke(.primary.opacity(0.12))
                    .frame(width: 28, height: 28)
                    .frame(width: 68)
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(alignment: .leading) {
            tile.color.displayColor
                .opacity(0.45)
                .frame(width: tile.isOn ? width * CGFloat(tile.brightness) / 100 : 0)
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(shape)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = max($0, 1) }
        .gesture(
            HorizontalPan(
                isEnabled: isReachable,
                onBegan: { brightnessAtDragStart = tile.isOn ? tile.brightness : 0 },
                onChanged: { distance in
                    onBrightness(brightnessAtDragStart + Int((distance / width * 100).rounded()))
                }
            )
        )
        .disabled(!isReachable)
        .opacity(isReachable ? 1 : 0.5)
        .animation(.snappy, value: tile.isOn)
        .sensoryFeedback(.impact(weight: .light), trigger: tile.isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.name)
        .accessibilityValue(statusText)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
        .accessibilityAdjustableAction { direction in
            let current = tile.isOn ? tile.brightness : 0
            switch direction {
            case .increment: onBrightness(current + 10)
            case .decrement: onBrightness(current - 10)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Change Color") { onColor() }
    }

    private var isReachable: Bool { tile.status != .unreachable }

    private var statusText: String {
        switch tile.status {
        case .off: String(localized: "Off")
        case .on: (Double(tile.brightness) / 100).formatted(.percent)
        case .unreachable: String(localized: "Not connected")
        case .failed: String(localized: "Didn't respond")
        }
    }
}

/// A sideways drag that leaves vertical drags to the scroll view around it.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onBegan: () -> Void
    let onChanged: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: onBegan()
        case .changed: onChanged(recognizer.translation(in: recognizer.view).x)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}
