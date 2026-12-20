import SwiftUI

/// Swap Option and Command on each connected external keyboard.
struct KeyboardSettingsView: View {
    var keyboardManager: KeyboardManager

    var body: some View {
        Form {
            Section {
                if keyboardManager.connectedKeyboards.isEmpty {
                    ContentUnavailableView(
                        "No compatible keyboard",
                        systemImage: "keyboard",
                        description: Text("Connect a non-Apple USB or Bluetooth keyboard.")
                    )
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                } else {
                    ModifierKeysDiagram()
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("When enabled, Win becomes Option and Alt becomes Command.")
                    ForEach(keyboardManager.connectedKeyboards) { keyboard in
                        Toggle(keyboardManager.displayName(for: keyboard), isOn: Binding(
                            get: { keyboardManager.isSwapped(keyboard) },
                            set: { keyboardManager.setSwapped($0, for: keyboard) }
                        ))
                    }
                }
            } header: {
                Text("Swap Option and Command")
            } footer: {
                if !keyboardManager.connectedKeyboards.isEmpty {
                    Text("macOS keeps this setting when FlowMod quits.")
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            keyboardManager.refreshMappingState()
        }
    }
}

/// The modifier row of a Windows keyboard, with what Win and Alt do once swapped.
private struct ModifierKeysDiagram: View {
    private struct Key: Identifiable {
        let label: String
        var remap: String? = nil
        var width: CGFloat = 68
        var id: String { label }
    }

    private let keys = [
        Key(label: "ctrl"),
        Key(label: "win", remap: "⌥ Option"),
        Key(label: "alt", remap: "⌘ Command"),
        Key(label: "space", width: 104),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(keys) { key in
                VStack(spacing: 5) {
                    keycap(key)
                    // Captions may be wider than their key, so they overflow instead of widening it.
                    Text(key.remap ?? " ")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(Color.accentColor)
                        .fixedSize()
                }
                .frame(width: key.width)
            }
        }
    }

    private func keycap(_ key: Key) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let highlighted = key.remap != nil
        return Text(key.label)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(highlighted ? .primary : .secondary)
            .frame(width: key.width, height: 30)
            .background(.quaternary, in: shape)
            .overlay(
                shape.strokeBorder(
                    highlighted ? Color.accentColor : Color.secondary.opacity(0.3),
                    lineWidth: 1
                )
            )
    }
}

#Preview {
    KeyboardSettingsView(keyboardManager: .shared)
        .frame(width: 560, height: 520)
}
