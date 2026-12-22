import Foundation

struct LightHome: Hashable {
    var lights: [Light]
    var groups: [LightGroup]
}

/// The connection to the lights. The screens only know about `LightStore`, and the store only
/// knows about this protocol, so a real connection can replace the simulated one.
protocol LightService {
    func loadHome() async throws -> LightHome
    /// Returns once the light has accepted the change.
    func apply(_ change: LightChange, to lightID: Light.ID) async throws
}

enum LightServiceError: Error {
    case notResponding
}
