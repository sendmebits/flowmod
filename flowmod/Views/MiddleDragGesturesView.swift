import SwiftUI

/// Settings for middle-button drag gestures
struct MiddleDragGesturesView: View {
    @Bindable var profile: ProfileSettings
    /// Global settings (drag threshold is shared across all mice)
    @Bindable var settings: Settings
    /// When set, profile controls are read-only; the shared drag distance stays editable.
    var preview: CustomizeProfileBanner? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingCustomShortcut: DragDirection?

    private var profileControlsDisabled: Bool { preview != nil }

    private var middleButtonConflict: CustomMouseButtonMapping? {
        profile.customMouseButtonMappings.first {
            $0.buttonNumber == 2 && $0.action != .middleClick
        }
    }
    
    var body: some View {
        Form {
            if let preview {
                preview
            }

            Section {
                Picker("Middle-button drag", selection: $profile.continuousGestures.animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.18)
                )) {
                    modeLabel("Trackpad gestures", "Gestures follow your movement like a trackpad swipe.")
                        .tag(true)
                    modeLabel("Custom actions", "Trigger an assigned action once per drag.")
                        .tag(false)
                }
                .labelsHidden()
                .pickerStyle(.radioGroup)
                .disabled(profileControlsDisabled)

                if let mapping = middleButtonConflict {
                    Label("Gestures are paused. In Buttons, set \(mapping.displayName) to Middle Click to use gestures.",
                          systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !profile.continuousGestures {
                    ForEach(DragDirection.allCases) { direction in
                        LabeledContent {
                            actionPicker(for: direction)
                        } label: {
                            Label(direction.rawValue, systemImage: direction.icon)
                        }
                        .disabled(profileControlsDisabled)
                        .transition(.opacity)
                    }
                }
            } header: {
                Text("Middle-button drag")
            }

            Section {
                LabeledContent {
                    HStack(spacing: 10) {
                        Slider(value: $settings.dragThreshold, in: 10...100, step: 5) {
                            Text("Drag distance")
                        }
                        .labelsHidden()
                        .accessibilityValue("\(Int(settings.dragThreshold)) pixels")

                        Text("\(Int(settings.dragThreshold)) px")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: 260)
                } label: {
                    Text("Drag distance")
                }
            } footer: {
                Text("How far to drag before a gesture starts. Applies to all mice.")
            }
        }
        .formStyle(.grouped)
        .sheet(item: $showingCustomShortcut) { direction in
            KeyRecorderSheet(title: "Record Shortcut for \(direction.rawValue)") { combo in
                if let combo = combo {
                    profile.middleDragMappings[direction] = .customShortcut(combo)
                }
                showingCustomShortcut = nil
            }
        }
    }
    
    private func modeLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private func actionPicker(for direction: DragDirection) -> some View {
        let binding = Binding<MouseAction>(
            get: { profile.middleDragMappings[direction] ?? .none },
            set: { newValue in
                if case .customShortcut = newValue {
                    showingCustomShortcut = direction
                } else {
                    profile.middleDragMappings[direction] = newValue
                }
            }
        )
        let currentAction = binding.wrappedValue
        
        return Menu {
            ForEach(MouseAction.allCases) { action in
                Button {
                    binding.wrappedValue = action
                } label: {
                    Label(action.displayName, systemImage: action.icon)
                }
            }
            
            Divider()
            
            Button {
                showingCustomShortcut = direction
            } label: {
                Label("Custom Shortcut…", systemImage: "keyboard")
            }
        } label: {
            if case .customShortcut = currentAction {
                MouseActionLabel(action: currentAction)
            } else {
                Label(currentAction.displayName, systemImage: currentAction.icon)
                    .lineLimit(1)
            }
        }
        .fixedSize()
        .accessibilityLabel("Action for \(direction.rawValue)")
        .accessibilityValue(currentAction.displayName)
    }
}

#Preview {
    MiddleDragGesturesView(profile: Settings.shared.defaultProfile, settings: Settings.shared)
        .frame(width: 560, height: 520)
}
