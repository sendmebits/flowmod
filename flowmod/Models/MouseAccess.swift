import ApplicationServices
import Foundation

enum MouseAccess {
    static func paneName(for version: OperatingSystemVersion) -> String {
        if version.majorVersion < 27 { return "Accessibility" }
        if version.majorVersion == 27 && version.minorVersion < 3 {
            return "Device Control and Data Access"
        }
        return "System & App Protection Override"
    }

    // An untargeted trust check on 27.3 can succeed for a single allowed app.
    // PostEvent's Boolean does not identify the scope of that grant.
    static func options(prompt: Bool) -> [String: Any] {
        var options: [String: Any] = [:]
        if #available(macOS 27.3, *) {
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = kAXTrustedCheckTargetAllApplications
        }
        if prompt {
            options[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String] = true
        }
        return options
    }

    static func isTrusted(prompt: Bool = false) -> Bool {
        let options = options(prompt: prompt)
        return AXIsProcessTrustedWithOptions(options.isEmpty ? nil : options as CFDictionary)
    }

    enum Action { case start, stop, none }

    // Grant changes may resume a paused tap, but must never undo Disable
    // or repeatedly retry a failed launch on every poll.
    static func action(granted: Bool, running: Bool, disabled: Bool, shouldStart: Bool) -> Action {
        guard granted, !disabled else { return running ? .stop : .none }
        return !running && shouldStart ? .start : .none
    }
}
