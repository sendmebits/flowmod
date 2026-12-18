import SwiftUI
import AppKit
import Observation
import ServiceManagement

/// Tracks whether the current onboarding experience has been completed.
@MainActor
@Observable
final class OnboardingManager {
    static let shared = OnboardingManager()

    private static let currentVersion = 1
    private static let completedVersionKey = "onboardingCompletedVersion"

    private(set) var isCompleted: Bool

    private init() {
        let defaults = UserDefaults.standard
        isCompleted = defaults.integer(forKey: Self.completedVersionKey) >= Self.currentVersion
    }

    func complete() {
        if Settings.shared.launchAtLogin {
            try? SMAppService.mainApp.register()
        }
        UserDefaults.standard.set(Self.currentVersion, forKey: Self.completedVersionKey)
        isCompleted = true
    }

    func completeIfNeeded() {
        guard !isCompleted else { return }
        complete()
    }
}

/// Owns the one setup window without adding a normal app window that would
/// appear on every launch of this menu-bar-only app.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()

    private var windowController: NSWindowController?

    func show() {
        if InstallLocation.needsRelocation {
            InstallLocationWindowController.shared.show()
            return
        }

        if let window = windowController?.window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = OnboardingView {
            OnboardingWindowController.shared.close()
        }
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "Welcome to FlowMod"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.delegate = self
        window.center()

        let controller = NSWindowController(window: window)
        windowController = controller
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        windowController?.close()
        windowController = nil
    }
}

struct OnboardingView: View {
    private enum Step {
        case welcome
        case permission
        case verification
    }

    var permissionManager = PermissionManager.shared
    var inputInterceptor = InputInterceptor.shared
    var deviceManager = DeviceManager.shared
    let onClose: () -> Void

    @State private var step: Step = .welcome
    @State private var permissionRequested = false

    private var isReady: Bool {
        inputInterceptor.isRunning
    }

    private var externalMice: [DeviceManager.HIDDevice] {
        var seen = Set<String>()
        return deviceManager.connectedDevices.filter { device in
            guard !device.isAppleDevice else { return false }
            return seen.insert(device.deviceKey).inserted
        }
    }

    private var externalMouseDisplayNames: [String] {
        let duplicateNames = Dictionary(grouping: externalMice, by: \.displayName)
        return externalMice.map { device in
            guard (duplicateNames[device.displayName]?.count ?? 0) > 1,
                  let qualifier = device.profileQualifier else {
                return device.displayName
            }
            return "\(device.displayName) (\(qualifier))"
        }.sorted()
    }

    private var externalMouseVerificationDetail: String {
        let names = externalMouseDisplayNames
        guard !names.isEmpty else { return "Not connected — optional for setup" }
        return names.joined(separator: ", ")
    }

    var body: some View {
        VStack(spacing: 0) {
            stepIndicator
                .padding(.top, 24)

            Group {
                switch step {
                case .welcome:
                    welcomeStep
                case .permission:
                    permissionStep
                case .verification:
                    verificationStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 560, height: 500)
        .background(.regularMaterial)
        .onAppear {
            permissionManager.checkPermission()
        }
        .onChange(of: permissionManager.hasAccessibilityPermission) { _, granted in
            guard granted else {
                if step == .verification {
                    permissionRequested = false
                    step = .permission
                }
                return
            }
            step = .verification

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                OnboardingWindowController.shared.show()
            }
        }
    }

    private var stepIndicator: some View {
        HStack(spacing: 8) {
            indicatorDot(active: step == .welcome, completed: step != .welcome)
            Capsule().fill(step == .welcome ? Color.secondary.opacity(0.25) : Color.accentColor)
                .frame(width: 28, height: 2)
            indicatorDot(active: step == .permission, completed: step == .verification)
            Capsule().fill(step == .verification ? Color.accentColor : Color.secondary.opacity(0.25))
                .frame(width: 28, height: 2)
            indicatorDot(active: step == .verification, completed: false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stepAccessibilityLabel)
    }

    private var stepAccessibilityLabel: String {
        switch step {
        case .welcome: return "Setup step 1 of 3, Welcome"
        case .permission: return "Setup step 2 of 3, \(PermissionManager.permissionPaneName)"
        case .verification: return "Setup step 3 of 3, Verification"
        }
    }

    private func indicatorDot(active: Bool, completed: Bool) -> some View {
        ZStack {
            Circle()
                .fill(active || completed ? Color.accentColor : Color.secondary.opacity(0.25))
                .frame(width: 10, height: 10)
            if completed {
                Image(systemName: "checkmark")
                    .font(.system(size: 6, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 22) {
            Spacer()

            Image(systemName: "computermouse.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Welcome to FlowMod")
                    .font(.largeTitle.bold())
                Text("Make your external mouse feel at home on your Mac.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 28) {
                welcomeFeature(icon: "water.waves", title: "Smooth scrolling")
                welcomeFeature(icon: "button.programmable", title: "Button actions")
                welcomeFeature(icon: "hand.draw", title: "Mouse gestures")
            }

            if !externalMouseDisplayNames.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        externalMouseDisplayNames.count == 1
                            ? "Detected: \(externalMouseDisplayNames[0])"
                            : "Detected: \(externalMouseDisplayNames.count) mice",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.callout)
                    .foregroundStyle(.green)

                    if externalMouseDisplayNames.count > 1 {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(externalMouseDisplayNames.enumerated()), id: \.offset) { _, mouseName in
                                Text(mouseName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.leading, 24)
                    }
                }
            } else {
                Label("No external mouse detected yet — you can connect one later", systemImage: "computermouse")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            onboardingButtons(primaryTitle: "Continue", primaryAction: continueFromWelcome)
        }
        .padding(28)
    }

    private func welcomeFeature(icon: String, title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(width: 110)
    }

    private var permissionStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Enable mouse controls", systemImage: "lock.shield.fill")
                .font(.title2.bold())

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("FlowMod needs permission to customize scrolling, buttons and gestures across your apps.")

                    if #available(macOS 27.3, *) {
                        VStack(alignment: .leading, spacing: 10) {
                            setupStep(1, "Open **System Settings**.")
                            setupStep(2, "Click **+**, then select **FlowMod** under **Recently Requested**.")
                            setupStep(3, "Choose **Override System Protections** and follow the prompts.")
                        }
                        if permissionRequested {
                            Text("FlowMod missing? Click **+** → **Choose App…** → **Applications** → **FlowMod** → **Add**.")
                                .font(.callout)
                        }
                    } else {
                        Text("Turn on FlowMod in \(PermissionManager.permissionSettingsPath).")
                        if permissionRequested {
                            Text("If no prompt appears, open System Settings.")
                                .font(.callout)
                        }
                    }

                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Label("FlowMod doesn’t read your photos or messages, or monitor what you type.", systemImage: "shield.checkered")
                            .foregroundStyle(.secondary)
                        DisclosureGroup("Learn more about privacy") {
                            VStack(alignment: .leading, spacing: 6) {
                                if #available(macOS 27.3, *) {
                                    Text("macOS warns about hidden photos and messages because this permission gives apps broad control of your Mac.")
                                }
                                Text("FlowMod uses this access to change mouse actions and send the shortcuts you assign. Your settings and mouse activity stay on your Mac.")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                        }
                    }
                    .font(.callout)

                    if permissionRequested {
                        DisclosureGroup("Already allowed access?") {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Check \(PermissionManager.permissionSettingsPath). If FlowMod is enabled, retry or relaunch.")
                                HStack {
                                    Button("Retry") { retrySetup() }
                                    Button("Relaunch FlowMod") { permissionManager.relaunchApp() }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                        }
                        .font(.callout)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 4)
            }

            HStack {
                Button("Not Now") { onClose() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if #available(macOS 27.3, *) {
                    Button("Open System Settings") {
                        permissionManager.openAccessibilitySettings(requestIfNeeded: !permissionRequested)
                        permissionRequested = true
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Open System Settings") {
                        permissionRequested = true
                        permissionManager.openAccessibilitySettings()
                    }
                    Button("Grant Access") {
                        permissionRequested = true
                        permissionManager.requestPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(32)
    }

    private func setupStep(_ number: Int, _ instruction: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number).")
                .fontWeight(.semibold)
                .foregroundStyle(Color.accentColor)
                .monospacedDigit()
            Text(instruction)
        }
        .accessibilityElement(children: .combine)
    }

    private var verificationStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                Text(isReady ? "FlowMod is ready" : "Let's verify your setup")
                    .font(.title.bold())
                Text(isReady
                     ? "Your mouse enhancements are active."
                     : "FlowMod is checking the required components.")
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                verificationRow(
                    title: "Input access",
                    detail: permissionManager.hasAccessibilityPermission ? "Granted" : "Required",
                    success: permissionManager.hasAccessibilityPermission
                )
                Divider().padding(.leading, 44)
                verificationRow(
                    title: "Mouse interceptor",
                    detail: inputInterceptor.isRunning ? "Running" : "Not running",
                    success: inputInterceptor.isRunning
                )
                Divider().padding(.leading, 44)
                verificationRow(
                    title: "External mouse",
                    detail: externalMouseVerificationDetail,
                    success: !externalMouseDisplayNames.isEmpty,
                    optional: true
                )
            }
            .padding(.horizontal, 14)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let startupError = inputInterceptor.startupError {
                Label(startupError, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !inputInterceptor.isRunning {
                HStack(spacing: 8) {
                    if !permissionManager.manuallyDisabled { ProgressView().controlSize(.small) }
                    Text(permissionManager.manuallyDisabled ? "FlowMod is disabled." : "Starting FlowMod…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack {
                if !isReady {
                    Button("Open System Settings") {
                        permissionManager.openAccessibilitySettings()
                    }
                }

                Spacer()

                if !inputInterceptor.isRunning {
                    Button("Try Again") { retrySetup() }
                    Button("Relaunch") { permissionManager.relaunchApp() }
                }

                Button("Finish") { finish() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isReady)
            }
        }
        .padding(32)
    }

    private func verificationRow(
        title: String,
        detail: String,
        success: Bool,
        optional: Bool = false
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: success ? "checkmark.circle.fill" : optional ? "circle.dashed" : "xmark.circle.fill")
                .font(.title3)
                .foregroundStyle(success ? Color.green : optional ? Color.secondary : Color.orange)
                .frame(width: 24)

            Text(title)
                .font(.callout)

            Spacer()

            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 11)
    }

    private func onboardingButtons(primaryTitle: String, primaryAction: @escaping () -> Void) -> some View {
        HStack {
            Button("Not Now") { onClose() }
                .keyboardShortcut(.cancelAction)

            Spacer()

            Button(primaryTitle, action: primaryAction)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func continueFromWelcome() {
        permissionManager.checkPermission()
        step = permissionManager.hasAccessibilityPermission ? .verification : .permission
    }

    private func retrySetup() {
        permissionManager.enable()
        step = permissionManager.hasAccessibilityPermission ? .verification : .permission
    }

    private func finish() {
        guard isReady else { return }
        OnboardingManager.shared.completeIfNeeded()
        onClose()
    }
}

#Preview {
    OnboardingView(onClose: {})
}
