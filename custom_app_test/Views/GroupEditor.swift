import SwiftUI

/// Names a group and picks its lights.
struct GroupEditor: View {
    @State var group: LightGroup
    let lights: [Light]
    let onSave: (LightGroup) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section { TextField("Name", text: $group.name) }
                Section {
                    ForEach(lights) { light in
                        let isMember = group.lightIDs.contains(light.id)
                        Button { toggle(light) } label: {
                            HStack {
                                Text(light.name)
                                Spacer()
                                if isMember { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isMember ? .isSelected : [])
                    }
                }
            }
            .navigationTitle("Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        group.name = trimmedName
                        onSave(group)
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty || group.lightIDs.isEmpty)
                }
            }
        }
    }

    private var trimmedName: String { group.name.trimmingCharacters(in: .whitespaces) }

    private func toggle(_ light: Light) {
        if group.lightIDs.contains(light.id) {
            group.lightIDs.removeAll { $0 == light.id }
        } else {
            group.lightIDs.append(light.id)
        }
    }
}
