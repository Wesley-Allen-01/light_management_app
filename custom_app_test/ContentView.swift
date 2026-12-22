import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let store: LightStore
    /// Takes the contents of a tinytuya snapshot and returns the names of skipped devices.
    /// `nil` when the lights are simulated.
    let importLights: ((Data) throws -> [String])?

    @Environment(\.scenePhase) private var scenePhase
    @State private var coloringTileID: LightTile.ID?
    @State private var editedGroup: LightGroup?
    @State private var isImporting = false
    @State private var importMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if let notice {
                        Text(notice)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if !store.lights.isEmpty {
                        groupSection
                        lightSection
                    }
                }
                // Without lights there is nothing to give the scroll view a width, and the overlay needs one.
                .frame(maxWidth: .infinity, alignment: .leading)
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
        .sheet(item: $editedGroup) { group in
            GroupEditor(group: group, lights: store.lights) { store.save($0) }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { importFile($0) }
        .alert(
            importMessage ?? "",
            isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })
        ) {}
        .sheet(isPresented: isColoring) {
            if let tile = coloringTile {
                ColorSheet(tile: tile) { store.setColor($0, of: tile) }
            }
        }
    }

    private var groupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Groups", addLabel: "Add Group") {
                editedGroup = LightGroup(id: UUID().uuidString, name: "", lightIDs: [])
            }
            ForEach(store.groupTiles) { tile in
                tileView(tile).contextMenu {
                    if let group = store.groups.first(where: { LightTile.id(for: $0) == tile.id }) {
                        Button("Edit", systemImage: "pencil") { editedGroup = group }
                        Button("Delete", systemImage: "trash", role: .destructive) { store.delete(group) }
                    }
                }
            }
        }
    }

    private var lightSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Lights", addLabel: "Add Lights", add: importLights == nil ? nil : { isImporting = true })
            ForEach(store.lightTiles) { tileView($0) }
        }
    }

    private func header(
        _ title: LocalizedStringKey, addLabel: LocalizedStringKey, add: (() -> Void)?
    ) -> some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.medium))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let add {
                Button(addLabel, systemImage: "plus", action: add)
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 32)
                    .contentShape(.rect)
            }
        }
        .foregroundStyle(.secondary)
    }

    private func tileView(_ tile: LightTile) -> some View {
        LightTileView(
            tile: tile,
            onToggle: { store.toggle(tile) },
            onBrightness: { store.setBrightness($0, of: tile) },
            onColor: { coloringTileID = tile.id }
        )
    }

    private var notice: LocalizedStringKey? {
        guard store.hasLoaded, !store.lights.isEmpty else { return nil }
        if store.loadFailed { return "Couldn't refresh. Pull down to try again." }
        if !store.lights.contains(where: \.isReachable) {
            return "None of your lights answered. Check that you're on your home Wi-Fi, and that Local Network is on for Lights in the Settings app."
        }
        return nil
    }

    private func importFile(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            let skipped = try importLights?(Data(contentsOf: url)) ?? []
            if !skipped.isEmpty {
                importMessage = String(localized: "Skipped devices this app can't control: \(skipped.formatted())")
            }
            Task { await store.refresh() }
        } catch {
            importMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if store.hasLoaded {
            if store.lights.isEmpty {
                ContentUnavailableView {
                    Label("No Lights", systemImage: "lightbulb")
                } description: {
                    Text("Choose the snapshot.json file that tinytuya saved.")
                } actions: {
                    if importLights != nil { Button("Choose File") { isImporting = true } }
                }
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
    ContentView(store: .simulated(), importLights: nil)
}
