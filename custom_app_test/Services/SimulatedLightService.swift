import Foundation

/// Pretend lights, for previews and for trying the app without any bulbs.
final class SimulatedLightService: LightService {
    private var lights: [Light]
    private let delay: Duration

    init(lights: [Light] = .sample, delay: Duration = .milliseconds(120)) {
        self.lights = lights
        self.delay = delay
    }

    func loadLights() async throws -> [Light] {
        try await Task.sleep(for: delay)
        return lights
    }

    func apply(_ change: LightChange, to lightID: Light.ID) async throws {
        try await Task.sleep(for: delay)
        guard let index = lights.firstIndex(where: { $0.id == lightID }),
              lights[index].isReachable
        else { throw LightServiceError.notResponding }
        lights[index].apply(change)
    }

    func findMissingLights() async -> Bool { false }
}

extension LightStore {
    static func simulated() -> LightStore {
        LightStore(service: SimulatedLightService(), groupStorage: .temporary([
            LightGroup(id: "living", name: "Living Room", lightIDs: ["sofa", "shelf"]),
            LightGroup(id: "bedroom", name: "Bedroom", lightIDs: ["bed-left", "bed-right"]),
        ]))
    }
}

extension [Light] {
    static let sample = [
        Light(id: "sofa", name: "Sofa Lamp", isOn: true, brightness: 70, color: .white(kelvin: 2700)),
        Light(id: "shelf", name: "Bookshelf", isOn: true, brightness: 45, color: .color(hue: 0.75, saturation: 0.7)),
        Light(id: "bed-left", name: "Left Bedside", isOn: false, brightness: 30, color: .white(kelvin: 2700)),
        Light(id: "bed-right", name: "Right Bedside", isOn: false, brightness: 30, color: .white(kelvin: 2700)),
        Light(id: "desk", name: "Desk", isOn: true, brightness: 100, color: .white(kelvin: 5000)),
        Light(id: "porch", name: "Porch", isOn: false, brightness: 80, color: .white(kelvin: 4000), isReachable: false),
    ]
}
