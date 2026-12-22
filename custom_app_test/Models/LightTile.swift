import Foundation

/// What one tile on the main screen shows. A single light and a group look and behave the same.
struct LightTile: Identifiable, Hashable {
    enum Status: Hashable {
        case off, on, unreachable, failed
    }

    static func id(for group: LightGroup) -> String { "group-\(group.id)" }

    let id: String
    let name: String
    let status: Status
    let isOn: Bool
    let brightness: Int
    let color: LightColor
    /// The lights this tile controls. Unreachable lights are left out.
    let lightIDs: [Light.ID]
}

extension LightTile {
    init(light: Light, failed: Bool) {
        self.init(id: "light-\(light.id)", name: light.name, lights: [light], failed: failed)
    }

    /// `members` are the group's lights. Returns `nil` for an empty group, which has nothing to control.
    init?(group: LightGroup, members: [Light], failed: Bool) {
        guard !members.isEmpty else { return nil }
        self.init(id: Self.id(for: group), name: group.name, lights: members, failed: failed)
    }

    /// `lights` must not be empty.
    private init(id: String, name: String, lights: [Light], failed: Bool) {
        let reachable = lights.filter(\.isReachable)
        let lit = reachable.filter(\.isOn)
        // With nothing lit, show what the lights will return to when switched on.
        let shown = lit.isEmpty ? (reachable.isEmpty ? lights : reachable) : lit

        self.id = id
        self.name = name
        isOn = !lit.isEmpty
        brightness = shown.map(\.brightness).reduce(0, +) / shown.count
        color = shown[0].color
        lightIDs = reachable.map(\.id)
        status = reachable.isEmpty ? .unreachable : failed ? .failed : lit.isEmpty ? .off : .on
    }
}
