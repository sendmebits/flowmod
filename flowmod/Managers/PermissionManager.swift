import Foundation
import AppKit
import Observation

/// Coordinates the user's enable preference, system permission and live tap.
@MainActor
@Observable
class PermissionManager {
    static let shared = PermissionManager()

    private(set) var hasAccessibilityPermission = false
    private static let disabledKey = "mouseRemappingDisabled"
    private(set) var manuallyDisabled = UserDefaults.standard.bool(forKey: disabledKey) {
        didSet { UserDefaults.standard.set(manuallyDisabled, forKey: Self.disabledKey) }
    }
    private var started = false

    private var checkTimer: Timer?
    private var currentPollInterval: TimeInterval = 5.0
    private var hasCompletedInitialCheck = false
    private let minPollInterval: TimeInterval = 1.0
    private let maxPollInterval: TimeInterval = 5.0
    @ObservationIgnored private var becomeActiveObserver: NSObjectProtocol?

    /// System Settings pane that hosts this permission.
    static var permissionPaneName: String {
        MouseAccess.paneName(for: ProcessInfo.processInfo.operatingSystemVersion)
    }

    static var permissionSettingsPath: String {
        "System Settings > Privacy & Security > \(permissionPaneName)"
    }

    private init() {
        becomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleApplicationBecameActive()
            }
        }
        checkPermission()
    }

    func begin() {
        started = true
        checkPermission(retry: true)
    }

    func disable() {
        manuallyDisabled = true
        InputInterceptor.shared.stop()
    }

    func enable() {
        manuallyDisabled = false
        checkPermission(retry: true)
    }

    func checkPermission(retry: Bool = false) {
        let hadPermission = hasAccessibilityPermission
        hasAccessibilityPermission = MouseAccess.isTrusted()

        let interceptor = InputInterceptor.shared
        if started && !InstallLocation.needsRelocation {
            switch MouseAccess.action(granted: hasAccessibilityPermission, running: interceptor.isRunning,
                                      disabled: manuallyDisabled, shouldStart: retry || !hadPermission) {
            case .start:
                interceptor.start(settings: Settings.shared, deviceManager: DeviceManager.shared)
                if interceptor.isRunning { OnboardingManager.shared.completeIfNeeded() }
            case .stop:
                interceptor.stop()
            case .none:
                interceptor.checkSessionTapHealth()
            }
        }

        // Poll rapidly while waiting for a grant and infrequently once trusted.
        if hasAccessibilityPermission {
            currentPollInterval = maxPollInterval
        } else {
            if hadPermission {
                currentPollInterval = minPollInterval
            } else if hasCompletedInitialCheck {
                currentPollInterval = min(currentPollInterval * 1.8, maxPollInterval)
            }
        }

        hasCompletedInitialCheck = true

        // AXIsProcessTrusted has no dependable revocation callback. Continue at
        // a low frequency after grant so removing access is reflected promptly.
        schedulePermissionCheck()
    }

    /// Prompt user for accessibility permission
    func requestPermission() {
        guard !InstallLocation.needsRelocation else {
            InstallLocationWindowController.shared.show()
            return
        }

        _ = MouseAccess.isTrusted(prompt: true)

        // Start monitoring for permission grant
        startPermissionMonitoring()
    }

    /// Open System Settings to the permission pane
    func openAccessibilitySettings(requestIfNeeded: Bool = false) {
        guard !InstallLocation.needsRelocation else {
            InstallLocationWindowController.shared.show()
            return
        }

        checkPermission()
        if requestIfNeeded {
            guard !hasAccessibilityPermission else { return }
            // The request can populate Recently Requested without showing an alert.
            // The result is asynchronous, so continue to Settings immediately.
            requestPermission()
        } else if !hasAccessibilityPermission {
            startPermissionMonitoring()
        }

        // On 27.3 Privacy_Accessibility still identifies the override pane.
        // Privacy_AccessibilityApps is the separate assistive technology pane.
        let privacy = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        let legacy = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        let candidates: [String]
        if #available(macOS 27.3, *) {
            candidates = [legacy, privacy + "?Privacy_Accessibility", privacy]
        } else {
            candidates = [privacy + "?Privacy_Accessibility", legacy, privacy]
        }
        for urlString in candidates {
            if let url = URL(string: urlString), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    /// Quit and reopen so a freshly granted TCC identity is picked up.
    /// Event taps often cannot be created in a process that launched untrusted.
    func relaunchApp() {
        guard !InstallLocation.needsRelocation else {
            InstallLocationWindowController.shared.show()
            return
        }

        let bundlePath = Bundle.main.bundleURL.path
        let escaped = bundlePath.replacingOccurrences(of: "'", with: "'\\''")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open '\(escaped)'"]
        try? task.run()
        NSApp.terminate(nil)
    }

    /// Start polling for permission changes
    private func startPermissionMonitoring() {
        currentPollInterval = minPollInterval
        schedulePermissionCheck()
    }

    private func handleApplicationBecameActive() {
        if !hasAccessibilityPermission {
            currentPollInterval = minPollInterval
        }
        checkPermission()
    }

    private func schedulePermissionCheck() {
        checkTimer?.invalidate()
        checkTimer = Timer.scheduledTimer(withTimeInterval: currentPollInterval, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPermission()
            }
        }
        checkTimer?.tolerance = currentPollInterval * 0.2
    }
}
