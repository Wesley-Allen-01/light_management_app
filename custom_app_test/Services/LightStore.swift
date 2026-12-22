import Foundation
import Observation

/// Holds the lights the screens show and sends changes to the lights.
///
/// Changes show up immediately. Each light has at most one request in flight, and changes made
/// meanwhile are merged into the next one, so dragging doesn't flood a bulb with requests.
/// If a request fails, the light goes back to the last state it confirmed.
@Observable
final class LightStore {
    private(set) var lights: [Light] = []
    private(set) var groups: [LightGroup]
    private(set) var failedLightIDs: Set<Light.ID> = []
    private(set) var hasLoaded = false
    private(set) var loadFailed = false

    @ObservationIgnored private let service: any LightService
    @ObservationIgnored private let groupStorage: GroupStorage
    @ObservationIgnored private var search: Task<Void, Never>?
    @ObservationIgnored private var confirmed: [Light.ID: Light] = [:]
    @ObservationIgnored private var pending: [Light.ID: LightChange] = [:]
    @ObservationIgnored private var senders: [Light.ID: Task<Void, Never>] = [:]
    /// Counts the changes made to each light, so a slow refresh can't overwrite a newer change.
    @ObservationIgnored private var changeCounts: [Light.ID: Int] = [:]

    init(service: any LightService, groupStorage: GroupStorage) {
        self.service = service
        self.groupStorage = groupStorage
        groups = groupStorage.load()
    }

    var lightTiles: [LightTile] {
        lights.map { LightTile(light: $0, failed: failedLightIDs.contains($0.id)) }
    }

    var groupTiles: [LightTile] {
        groups.compactMap { group in
            LightTile(
                group: group,
                members: lights.filter { group.lightIDs.contains($0.id) },
                failed: !failedLightIDs.isDisjoint(with: group.lightIDs)
            )
        }
    }

    /// Adds a group, or replaces the one with the same ID.
    func save(_ group: LightGroup) {
        if let index = groups.firstIndex(where: { $0.id == group.id }) {
            groups[index] = group
        } else {
            groups.append(group)
        }
        groupStorage.save(groups)
    }

    func delete(_ group: LightGroup) {
        groups.removeAll { $0.id == group.id }
        groupStorage.save(groups)
    }

    /// Loads the lights, then looks for any that didn't answer without making the caller wait.
    func refresh() async {
        await load()
        guard search == nil, lights.contains(where: { !$0.isReachable }) else { return }
        search = Task {
            if await service.findMissingLights() { await load() }
            search = nil
        }
    }

    private func load() async {
        let countsBefore = changeCounts
        let busyBefore = Set(senders.keys)
        do {
            let loadedLights = try await service.loadLights()
            let shown = Dictionary(uniqueKeysWithValues: lights.map { ($0.id, $0) })
            var newConfirmed: [Light.ID: Light] = [:]
            lights = loadedLights.map { loaded in
                let changedMeanwhile = busyBefore.contains(loaded.id)
                    || changeCounts[loaded.id] != countsBefore[loaded.id]
                if changedMeanwhile, let current = shown[loaded.id] {
                    newConfirmed[loaded.id] = confirmed[loaded.id]
                    return current
                }
                newConfirmed[loaded.id] = loaded
                failedLightIDs.remove(loaded.id)
                return loaded
            }
            confirmed = newConfirmed
            hasLoaded = true
            loadFailed = false
        } catch {
            // The system cancels a refresh when its screen goes away. That isn't a failure.
            if !Task.isCancelled { loadFailed = true }
        }
    }

    /// Turns a group off if any of its lights are on, and on otherwise.
    func toggle(_ tile: LightTile) {
        send(LightChange(isOn: !tile.isOn), to: tile.lightIDs)
    }

    /// Also turns the lights on, since dimming a dark light would show nothing.
    func setBrightness(_ brightness: Int, of tile: LightTile) {
        let level = min(max(brightness, 1), 100)
        send(LightChange(isOn: true, brightness: level), to: tile.lightIDs)
    }

    /// Also turns the lights on, for the same reason.
    func setColor(_ color: LightColor, of tile: LightTile) {
        send(LightChange(isOn: true, color: color), to: tile.lightIDs)
    }

    /// Waits until every change has been sent.
    func waitUntilIdle() async {
        while let sender = senders.values.first {
            await sender.value
        }
    }

    private func send(_ change: LightChange, to lightIDs: [Light.ID]) {
        for id in lightIDs {
            guard let index = lights.firstIndex(where: { $0.id == id }) else { continue }
            var updated = lights[index]
            updated.apply(change)
            // Dragging reports the same whole percent many times.
            guard updated != lights[index] || failedLightIDs.contains(id) else { continue }

            lights[index] = updated
            failedLightIDs.remove(id)
            changeCounts[id, default: 0] += 1
            pending[id, default: LightChange()].merge(change)
            if senders[id] == nil {
                senders[id] = Task { await sendPending(to: id) }
            }
        }
    }

    private func sendPending(to id: Light.ID) async {
        while let change = pending.removeValue(forKey: id) {
            do {
                try await service.apply(change, to: id)
                confirmed[id]?.apply(change)
            } catch {
                pending[id] = nil
                failedLightIDs.insert(id)
                if let index = lights.firstIndex(where: { $0.id == id }), let known = confirmed[id] {
                    lights[index] = known
                }
            }
        }
        senders[id] = nil
    }
}
