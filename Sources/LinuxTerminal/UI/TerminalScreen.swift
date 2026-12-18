import SwiftUI
import WebKit

struct TerminalScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            VStack(spacing: 0) {
                if model.persistenceMessage.isEmpty == false {
                    Text(model.persistenceMessage)
                        .font(.caption)
                        .foregroundStyle(DesignSystem.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.yellow.opacity(0.25))
                        .accessibilityLabel(model.persistenceMessage)
                }
                ZStack {
                    terminal
                    overlay
                }
            }
            .background(DesignSystem.background)
            .navigationTitle(model.screenTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        model.showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Settings")
                    .accessibilityHint("Opens terminal settings")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                KeyboardAccessoryBar()
            }
            .sheet(isPresented: $model.showSettings) {
                SettingsSheet()
                    .environment(model)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { model.start() }
        .onChange(of: scenePhase) { _, phase in
            model.sceneChanged(phase)
        }
        .sensoryFeedback(.selection, trigger: model.bellCount)
    }

    @ViewBuilder
    private var terminal: some View {
        if let page = model.bridge?.page {
            WebView(page)
                .background(DesignSystem.background)
                .accessibilityLabel("Linux terminal")
                .accessibilityHint("Interactive Linux shell")
        } else {
            DesignSystem.background
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch model.phase {
        case .booting:
            BootOverlayView()
        case .ready:
            EmptyView()
        case .unsupported(let detail):
            UnsupportedView(
                title: "This device cannot run Linux",
                detail: detail,
                actionTitle: "Retry",
                action: { model.retry() }
            )
        case .failed(let detail):
            UnsupportedView(
                title: "Linux failed to start",
                detail: detail,
                actionTitle: "Retry",
                action: { model.retry() }
            )
        case .exited(let detail):
            UnsupportedView(
                title: "Linux stopped",
                detail: detail,
                actionTitle: "Restart",
                action: { model.retry() }
            )
        }
    }
}
