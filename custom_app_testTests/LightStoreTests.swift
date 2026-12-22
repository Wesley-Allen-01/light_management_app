import Foundation
import Testing
@testable import custom_app_test

@MainActor
struct LightStoreTests {
    /// Records what it is sent, and can hold each request until the test releases it.
    final class FakeService: LightService {
        var lights: [Light]
        var sent: [LightChange] = []
        var searches = 0
        var failing = false
        var holdRequests = false
        var holdLoads = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        init(lights: [Light]) { self.lights = lights }

        func loadLights() async throws -> [Light] {
            let snapshot = lights
            if holdLoads { await withCheckedContinuation { waiting.append($0) } }
            if failing { throw LightServiceError.notResponding }
            return snapshot
        }

        func apply(_ change: LightChange, to lightID: Light.ID) async throws {
            sent.append(change)
            if holdRequests { await withCheckedContinuation { waiting.append($0) } }
            if failing { throw LightServiceError.notResponding }
            if let index = lights.firstIndex(where: { $0.id == lightID }) {
                lights[index].apply(change)
            }
        }

        func findMissingLights() async -> Bool {
            searches += 1
            for index in lights.indices { lights[index].isReachable = true }
            return true
        }

        func waitForHeldRequest() async {
            while waiting.isEmpty { await Task.yield() }
        }

        func release() {
            holdRequests = false
            holdLoads = false
            waiting.forEach { $0.resume() }
            waiting = []
        }
    }

    private func makeStore(_ lights: [Light], groups: [LightGroup] = []) async -> (LightStore, FakeService) {
        let service = FakeService(lights: lights)
        let store = LightStore(service: service, groupStorage: .temporary(groups))
        await store.refresh()
        return (store, service)
    }

    private func light(_ id: String, isOn: Bool = false, brightness: Int = 50, isReachable: Bool = true) -> Light {
        Light(id: id, name: id, isOn: isOn, brightness: brightness, color: .white(kelvin: 2700), isReachable: isReachable)
    }

    @Test func changeShowsBeforeTheLightAnswers() async {
        let (store, service) = await makeStore([light("a")])
        service.holdRequests = true
        store.toggle(store.lightTiles[0])
        #expect(store.lights[0].isOn)
        await service.waitForHeldRequest()
        #expect(!service.lights[0].isOn)
        service.release()
        await store.waitUntilIdle()
        #expect(service.lights[0].isOn)
    }

    @Test func draggingSendsOnlyTheLatestBrightness() async {
        let (store, service) = await makeStore([light("a", isOn: true)])
        service.holdRequests = true
        store.setBrightness(51, of: store.lightTiles[0])
        await service.waitForHeldRequest()
        for level in 52...90 { store.setBrightness(level, of: store.lightTiles[0]) }
        service.release()
        await store.waitUntilIdle()
        #expect(service.sent.map(\.brightness) == [51, 90])
        #expect(store.lights[0].brightness == 90)
    }

    @Test func failedChangeGoesBackAndIsMarked() async {
        let (store, service) = await makeStore([light("a", isOn: true, brightness: 40)])
        service.failing = true
        store.setBrightness(80, of: store.lightTiles[0])
        await store.waitUntilIdle()
        #expect(store.lights[0].brightness == 40)
        #expect(store.lightTiles[0].status == .failed)

        service.failing = false
        store.setBrightness(80, of: store.lightTiles[0])
        await store.waitUntilIdle()
        #expect(store.lights[0].brightness == 80)
        #expect(store.lightTiles[0].status == .on)
    }

    @Test func slowRefreshDoesNotUndoANewerChange() async {
        let (store, service) = await makeStore([light("a")])
        service.holdLoads = true
        let refresh = Task { await store.refresh() }
        await service.waitForHeldRequest()
        store.toggle(store.lightTiles[0])
        await store.waitUntilIdle()
        service.release()
        await refresh.value
        #expect(store.lights[0].isOn)
    }

    @Test func failedRefreshKeepsTheLights() async {
        let (store, service) = await makeStore([light("a")])
        service.failing = true
        await store.refresh()
        #expect(store.lights.count == 1)
        #expect(store.loadFailed)
    }

    @Test func groupTurnsOffWhenAnyLightIsOn() async {
        let group = LightGroup(id: "g", name: "g", lightIDs: ["a", "b"])
        let (store, _) = await makeStore([light("a", isOn: true), light("b"), light("c", isOn: true)], groups: [group])
        store.toggle(store.groupTiles[0])
        #expect(store.lights.map(\.isOn) == [false, false, true])
        store.toggle(store.groupTiles[0])
        #expect(store.lights.map(\.isOn) == [true, true, true])
        await store.waitUntilIdle()
    }

    @Test func groupSkipsUnreachableLights() {
        let group = LightGroup(id: "g", name: "g", lightIDs: ["a", "b"])
        let members = [light("a", isOn: true, brightness: 60), light("b", isOn: true, brightness: 100, isReachable: false)]
        let tile = LightTile(group: group, members: members, failed: false)
        #expect(tile?.brightness == 60)
        #expect(tile?.lightIDs == ["a"])
    }

    @Test func refreshLooksForUnreachableLights() async {
        let (store, service) = await makeStore([light("a"), light("b", isReachable: false)])
        while !store.lights.allSatisfy(\.isReachable) { await Task.yield() }
        #expect(service.searches == 1)
    }

    @Test func groupsAreSavedAndDeleted() async {
        var saved: [LightGroup] = []
        let store = LightStore(
            service: FakeService(lights: [light("a")]),
            groupStorage: GroupStorage(load: { [] }, save: { saved = $0 })
        )
        var group = LightGroup(id: "g", name: "Den", lightIDs: ["a"])
        store.save(group)
        group.name = "Office"
        store.save(group)
        #expect(saved.map(\.name) == ["Office"])
        store.delete(group)
        #expect(saved.isEmpty)
    }

    @Test func dimmingTurnsALightOnAndStaysInRange() async {
        let (store, _) = await makeStore([light("a")])
        store.setBrightness(-20, of: store.lightTiles[0])
        #expect(store.lights[0].isOn)
        #expect(store.lights[0].brightness == 1)
        store.setBrightness(140, of: store.lightTiles[0])
        #expect(store.lights[0].brightness == 100)
        await store.waitUntilIdle()
    }
}
