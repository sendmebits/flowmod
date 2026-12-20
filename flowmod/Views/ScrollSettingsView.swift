import SwiftUI

/// Settings for scroll direction, smoothing, and modifier-key behaviors
struct ScrollSettingsView: View {
    @Bindable var profile: ProfileSettings
    var preview: CustomizeProfileBanner? = nil
    
    var body: some View {
        Form {
            if let preview {
                preview
            }

            Group {
                Section {
                    Toggle("Reverse scroll direction", isOn: $profile.reverseScrollEnabled)

                    Picker("Smooth scrolling", selection: $profile.smoothScrolling) {
                        ForEach(SmoothScrolling.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.menu)

                    Toggle(isOn: $profile.preciseScrolling) {
                        Text("Automatic precision")
                        Text("Scroll less when turning the wheel slowly.")
                    }
                } header: {
                    Text("Scrolling")
                } footer: {
                    Text("Apple trackpads and Magic Mouse aren't affected.")
                }

                Section {
                    modifierToggle("Scroll horizontally", key: "⇧ Shift", isOn: $profile.shiftHorizontalScroll)
                    modifierToggle("Scroll slower", key: "⌥ Option", isOn: $profile.optionPrecisionScroll)
                    modifierToggle("Scroll faster", key: "⌃ Control", isOn: $profile.controlFastScroll)
                    modifierToggle("Zoom", key: "⌘ Command", isOn: $profile.commandZoomScroll)
                } header: {
                    Text("Scroll shortcuts")
                }
            }
            .disabled(preview != nil)
        }
        .formStyle(.grouped)
    }

    private func modifierToggle(_ title: String, key: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack {
                Text(title)
                Spacer()
                ShortcutKeycap(value: key).foregroundStyle(.secondary)
            }
        }
        .accessibilityHint("Hold \(key.dropFirst(2)) while scrolling")
    }
}

#Preview {
    ScrollSettingsView(profile: Settings.shared.defaultProfile)
        .frame(width: 560, height: 520)
}
