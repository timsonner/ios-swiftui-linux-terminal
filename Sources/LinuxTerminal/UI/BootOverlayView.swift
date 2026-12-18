import SwiftUI

struct BootOverlayView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
                .tint(DesignSystem.text)
                .accessibilityLabel("Starting")
            Text("Starting Alpine Linux")
                .font(.headline)
                .foregroundStyle(DesignSystem.text)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignSystem.background)
        .accessibilityElement(children: .combine)
    }
}
