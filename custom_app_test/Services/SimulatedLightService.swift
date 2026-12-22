import Foundation

/// Pretend lights, so the app can be built and used before the real connection exists.
final class SimulatedLightService: LightService {
    private var home: LightHome
    private let delay: Duration

    init(home: LightHome = .sample, delay: Duration = .milliseconds(120)) {
        self.home = home
        self.delay = delay
    }

    func loadHome() async throws -> LightHome {
        try await Task.sleep(for: delay)
        return home
    }

    func apply(_ change: LightChange, to lightID: Light.ID) async throws {
        try await Task.sleep(for: delay)
        guard let index = home.lights.firstIndex(where: { $0.id == lightID }),
              home.lights[index].isReachable
        else { throw LightServiceError.notResponding }
        home.lights[index].apply(change)
    }
}

extension LightHome {
    static let sample = LightHome(
        lights: [
            Light(id: "sofa", name: "Sofa Lamp", isOn: true, brightness: 70, color: .white(kelvin: 2700)),
            Light(id: "shelf", name: "Bookshelf", isOn: true, brightness: 45, color: .color(hue: 0.75, saturation: 0.7)),
            Light(id: "bed-left", name: "Left Bedside", isOn: false, brightness: 30, color: .white(kelvin: 2700)),
            Light(id: "bed-right", name: "Right Bedside", isOn: false, brightness: 30, color: .white(kelvin: 2700)),
            Light(id: "desk", name: "Desk", isOn: true, brightness: 100, color: .white(kelvin: 5000)),
            Light(id: "porch", name: "Porch", isOn: false, brightness: 80, color: .white(kelvin: 4000), isReachable: false),
        ],
        groups: [
            LightGroup(id: "living", name: "Living Room", lightIDs: ["sofa", "shelf"]),
            LightGroup(id: "bedroom", name: "Bedroom", lightIDs: ["bed-left", "bed-right"]),
        ]
    )
}
