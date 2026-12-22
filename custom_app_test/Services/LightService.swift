import Foundation

/// The connection to the lights. The screens only know about `LightStore`, and the store only
/// knows about this protocol, so a real connection can replace the simulated one.
protocol LightService {
    /// Lights that don't answer are included, marked as unreachable.
    func loadLights() async throws -> [Light]
    /// Returns once the light has accepted the change.
    func apply(_ change: LightChange, to lightID: Light.ID) async throws
    /// Makes a slower attempt to reach unreachable lights. Returns true if loading again would help.
    func findMissingLights() async -> Bool
}

enum LightServiceError: Error {
    case notResponding
}
