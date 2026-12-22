import SwiftUI

struct ContentView: View {
    let store: LightStore

    @Environment(\.scenePhase) private var scenePhase
    @State private var coloringTileID: LightTile.ID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if store.loadFailed, store.hasLoaded {
                        Text("Couldn't refresh. Pull down to try again.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    section("Groups", tiles: store.groupTiles)
                    section("Lights", tiles: store.lightTiles)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .navigationTitle("Home")
            .refreshable { await store.refresh() }
            .overlay { placeholder }
        }
        // Runs at launch and each time the app comes back, since lights change outside the app too.
        .task(id: scenePhase) {
            if scenePhase == .active { await store.refresh() }
        }
        .sheet(isPresented: isColoring) {
            if let tile = coloringTile {
                ColorSheet(tile: tile) { store.setColor($0, of: tile) }
            }
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, tiles: [LightTile]) -> some View {
        if !tiles.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(tiles) { tile in
                    LightTileView(
                        tile: tile,
                        onToggle: { store.toggle(tile) },
                        onBrightness: { store.setBrightness($0, of: tile) },
                        onColor: { coloringTileID = tile.id }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if store.hasLoaded {
            if store.lights.isEmpty {
                ContentUnavailableView("No Lights", systemImage: "lightbulb")
            }
        } else if store.loadFailed {
            ContentUnavailableView {
                Label("Can't Reach Your Lights", systemImage: "wifi.exclamationmark")
            } actions: {
                Button("Try Again") { Task { await store.refresh() } }
            }
        } else {
            ProgressView()
        }
    }

    /// Looked up by ID so the sheet follows the light's current state.
    private var coloringTile: LightTile? {
        (store.groupTiles + store.lightTiles).first { $0.id == coloringTileID }
    }

    private var isColoring: Binding<Bool> {
        Binding(
            get: { coloringTile != nil },
            set: { if !$0 { coloringTileID = nil } }
        )
    }
}

#Preview {
    ContentView(store: LightStore(service: SimulatedLightService()))
}
