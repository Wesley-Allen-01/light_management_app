import Foundation

/// Where groups are kept. They belong to the app, because the bulbs don't know about them.
struct GroupStorage {
    var load: () -> [LightGroup]
    var save: ([LightGroup]) -> Void

    static let onDevice = GroupStorage(
        load: {
            UserDefaults.standard.data(forKey: "groups")
                .flatMap { try? JSONDecoder().decode([LightGroup].self, from: $0) } ?? []
        },
        save: { UserDefaults.standard.set(try? JSONEncoder().encode($0), forKey: "groups") }
    )

    /// For simulated lights, previews and tests. Nothing is saved.
    static func temporary(_ groups: [LightGroup] = []) -> GroupStorage {
        GroupStorage(load: { groups }, save: { _ in })
    }
}
