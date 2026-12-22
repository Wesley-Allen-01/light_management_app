import SwiftUI

@main struct MyApp: App {
    @State private var store = LightStore(service: SimulatedLightService())

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
        }
    }
}
