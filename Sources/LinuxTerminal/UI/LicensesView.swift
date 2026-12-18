import SwiftUI

struct LicensesView: View {
    private struct LicenseText: Identifiable {
        var name: String
        var text: String
        var id: String { name }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(licenseFiles) { item in
                    Text(item.name)
                        .font(.headline)
                        .foregroundStyle(DesignSystem.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(item.text)
                        .font(.footnote)
                        .foregroundStyle(DesignSystem.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(DesignSystem.background)
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var licenseFiles: [LicenseText] {
        guard let root = Bundle.module.resourceURL?.appendingPathComponent("Licenses") else { return [] }
        let names = [
            "THIRD-PARTY.md",
            "unkernel-LICENSE",
            "unkernel-LICENSE-MIT",
            "unkernel-THIRD-PARTY.md",
            "xterm-LICENSE",
            "addon-fit-LICENSE",
        ]
        return names.compactMap { name in
            let url = root.appendingPathComponent(name)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return LicenseText(name: name, text: text)
        }
    }
}
