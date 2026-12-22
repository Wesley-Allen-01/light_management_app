import SwiftUI

@main struct MyApp: App {
    @State private var store: LightStore
    private let importLights: ((Data) throws -> [String])?

    init() {
        // Add this argument to the Xcode scheme to try the app without any bulbs.
        if ProcessInfo.processInfo.arguments.contains("--simulated-lights") {
            _store = State(initialValue: .simulated())
            importLights = nil
        } else {
            let service = TuyaLightService()
            _store = State(initialValue: LightStore(service: service, groupStorage: .onDevice))
            importLights = service.importSnapshot
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(store: store, importLights: importLights)
        }
    }
}
