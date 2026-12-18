import LinuxTerminalCore
import SwiftUI

struct KeyboardAccessoryBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                keyButton("Esc", label: "Escape", hint: "Sends the Escape key", key: .escape)
                keyButton("Tab", label: "Tab", hint: "Sends the Tab key", key: .tab)
                ctrlButton
                keyButton("Ctrl-C", label: "Control C", hint: "Sends Control C", key: .controlC)
                keyButton("Left", label: "Left arrow", hint: "Moves the cursor left", key: .arrowLeft)
                keyButton("Down", label: "Down arrow", hint: "Moves the cursor down", key: .arrowDown)
                keyButton("Up", label: "Up arrow", hint: "Moves the cursor up", key: .arrowUp)
                keyButton("Right", label: "Right arrow", hint: "Moves the cursor right", key: .arrowRight)
                keyButton("|", label: "Pipe", hint: "Inserts a vertical bar", key: .pipe)
                keyButton("/", label: "Slash", hint: "Inserts a slash", key: .slash)
                keyButton("-", label: "Dash", hint: "Inserts a hyphen", key: .dash)
                keyButton("Home", label: "Home", hint: "Moves to the start of the line", key: .home)
                keyButton("End", label: "End", hint: "Moves to the end of the line", key: .end)
                PasteButton(payloadType: String.self) { strings in
                    model.paste(strings.joined())
                }
                .font(.body.monospaced())
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Paste")
                .accessibilityHint("Pastes copied text into the terminal")
                Button {
                    model.hideKeyboard()
                } label: {
                    Text("Hide")
                        .font(.body.monospaced())
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(DesignSystem.text)
                .accessibilityLabel("Hide keyboard")
                .accessibilityHint("Dismisses the keyboard")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(DesignSystem.panel)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Terminal keys")
    }

    private var ctrlButton: some View {
        Button {
            model.toggleCtrl()
        } label: {
            Text("Ctrl")
                .font(.body.monospaced())
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .tint(model.ctrlLatched ? Color.accentColor : DesignSystem.text)
        .accessibilityLabel("Control")
        .accessibilityHint("Holds Control for the next key")
        .accessibilityValue(model.ctrlLatched ? "On" : "Off")
        .modifier(SelectedTrait(on: model.ctrlLatched))
    }

    private func keyButton(_ title: String, label: String, hint: String, key: AccessoryKey) -> some View {
        Button {
            model.send(key)
        } label: {
            Text(title)
                .font(.body.monospaced())
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .tint(DesignSystem.text)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }
}

private struct SelectedTrait: ViewModifier {
    var on: Bool

    func body(content: Content) -> some View {
        if on {
            content.accessibilityAddTraits(.isSelected)
        } else {
            content
        }
    }
}
