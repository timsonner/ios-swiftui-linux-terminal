import SwiftUI

struct UnsupportedView: View {
    var title: String
    var detail: String
    var actionTitle: String
    var action: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.headline)
                .foregroundStyle(DesignSystem.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                Text(detail.isEmpty ? "The terminal could not start." : detail)
                    .font(.footnote)
                    .foregroundStyle(DesignSystem.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 240)
            Button(actionTitle, action: action)
                .font(.body)
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.borderedProminent)
                .accessibilityHint("Loads the terminal again")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignSystem.background)
    }
}
