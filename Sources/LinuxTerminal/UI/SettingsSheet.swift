import SwiftUI

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $model.fontSize, in: 10...24) {
                        Text("Terminal font size")
                            .font(.body)
                    }
                    .accessibilityHint("Changes the monospaced terminal font from 10 to 24 points")
                    .onChange(of: model.fontSize) { _, newValue in
                        model.updateFontSize(newValue)
                    }
                    Text("\(model.fontSize) pt")
                        .font(.caption)
                        .accessibilityLabel("Font size \(model.fontSize) points")
                } header: {
                    Text("Terminal")
                        .font(.caption)
                }
                Section {
                    Button("Reset Linux data", role: .destructive) {
                        confirmReset = true
                    }
                    .font(.body)
                    .frame(minHeight: 44)
                    .accessibilityHint("Deletes the saved Linux disk and starts Alpine again")
                } header: {
                    Text("Storage")
                        .font(.caption)
                }
                Section {
                    NavigationLink("Licenses") {
                        LicensesView()
                    }
                    .font(.body)
                    .frame(minHeight: 44)
                    .accessibilityHint("Shows third party licenses")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.body)
                    .accessibilityHint("Closes settings")
                }
            }
            .confirmationDialog(
                "Reset Linux data",
                isPresented: $confirmReset,
                titleVisibility: .visible
            ) {
                Button("Reset", role: .destructive) {
                    model.resetDataDisk()
                    dismiss()
                }
                .accessibilityHint("Deletes the saved Linux disk")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes the saved Linux disk and starts Alpine again.")
                    .font(.body)
            }
        }
        .preferredColorScheme(.dark)
    }
}
