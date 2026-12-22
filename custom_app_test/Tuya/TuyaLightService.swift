import Foundation

/// Controls Tuya bulbs directly over the home network, without Tuya's cloud.
final class TuyaLightService: LightService {
    private let vault: BulbVault
    private var bulbs: [TuyaBulb]
    private var connections: [TuyaBulb.ID: BulbConnection] = [:]
    private var known: [TuyaBulb.ID: Light] = [:]
    private var isSearching = false

    init(vault: BulbVault = BulbVault()) {
        self.vault = vault
        bulbs = vault.load()
    }

    /// Replaces the saved bulbs with the ones in a tinytuya snapshot. Returns the names of skipped devices.
    func importSnapshot(_ data: Data) throws -> [String] {
        let (imported, skipped) = try TuyaBulb.bulbs(fromSnapshot: data)
        try vault.save(imported)
        bulbs = imported
        connections = [:]
        known = known.filter { id, _ in imported.contains { $0.id == id } }
        return skipped
    }

    func loadLights() async throws -> [Light] {
        await withTaskGroup(of: Light.self) { group in
            for bulb in bulbs {
                group.addTask { await self.load(bulb) }
            }
            var loaded: [Light.ID: Light] = [:]
            for await light in group { loaded[light.id] = light }
            return bulbs.compactMap { loaded[$0.id] }
        }
    }

    func apply(_ change: LightChange, to lightID: Light.ID) async throws {
        guard let bulb = bulbs.first(where: { $0.id == lightID }), var light = known[lightID] else {
            throw LightServiceError.notResponding
        }
        light.apply(change)
        try await connection(to: bulb).control(BulbStatus.points(for: change, on: light))
        known[lightID]?.apply(change)
    }

    /// Routers can give a bulb a new address. This looks for the missing bulbs across the network.
    func findMissingLights() async -> Bool {
        let missing = bulbs.filter { known[$0.id]?.isReachable != true }
        guard !missing.isEmpty, !isSearching else { return false }
        isSearching = true
        defer { isSearching = false }

        let inUse = Set(bulbs.map(\.address)).subtracting(missing.map(\.address))
        let found = await BulbFinder.find(missing, skipping: inUse)
        guard !found.isEmpty else { return false }
        for index in bulbs.indices {
            guard let address = found[bulbs[index].id] else { continue }
            bulbs[index].address = address
            connections[bulbs[index].id] = nil
        }
        // If saving fails, the app still works now and searches again next time.
        try? vault.save(bulbs)
        return true
    }

    private func load(_ bulb: TuyaBulb) async -> Light {
        var light = known[bulb.id]
            ?? Light(id: bulb.id, name: bulb.name, isOn: false, brightness: 100, color: .white(kelvin: 2700))
        light.name = bulb.name
        do {
            BulbStatus.update(&light, from: try await connection(to: bulb).status())
            light.isReachable = true
        } catch {
            light.isReachable = false
        }
        known[bulb.id] = light
        return light
    }

    private func connection(to bulb: TuyaBulb) -> BulbConnection {
        if let existing = connections[bulb.id] { return existing }
        let connection = BulbConnection(bulb: bulb)
        connections[bulb.id] = connection
        return connection
    }
}

/// Sends requests to one bulb, one at a time, and reconnects when the connection has dropped.
/// Bulbs drop idle connections, and iOS drops them while the app is in the background.
private final class BulbConnection {
    private let bulb: TuyaBulb
    private var session: TuyaSession?
    private var lastRequest: Task<Data, any Error>?

    init(bulb: TuyaBulb) {
        self.bulb = bulb
    }

    func status() async throws -> [String: Any] {
        let answer = try await request(.query, payload: Data("{}".utf8))
        guard let json = try JSONSerialization.jsonObject(with: answer) as? [String: Any],
              let points = json["dps"] as? [String: Any]
        else { throw TuyaError.badResponse }
        return points
    }

    func control(_ points: [String: Any]) async throws {
        let message: [String: Any] = [
            "protocol": 5,
            "t": Int(Date.now.timeIntervalSince1970),
            "data": ["dps": points],
        ]
        // Control messages carry a version header: "3.5" and twelve zero bytes.
        let header = Data("3.5".utf8) + Data(count: 12)
        _ = try await request(.control, payload: header + JSONSerialization.data(withJSONObject: message))
    }

    private func request(_ command: TuyaFrame.Command, payload: Data) async throws -> Data {
        let previous = lastRequest
        let task = Task {
            _ = await previous?.result
            return try await perform(command, payload: payload)
        }
        lastRequest = task
        return try await task.value
    }

    private func perform(_ command: TuyaFrame.Command, payload: Data) async throws -> Data {
        if let session, let answer = try? await session.request(command, payload: payload) {
            return answer
        }
        session?.close()
        session = nil
        let fresh = try await TuyaSession.open(address: bulb.address, localKey: bulb.localKey)
        let answer = try await fresh.request(command, payload: payload)
        session = fresh
        return answer
    }
}
