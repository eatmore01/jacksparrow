import Foundation
import IOKit.hidsystem

/// Global HID pointer parameters for mice (the same knobs System Settings → Mouse drives).
///
/// They live in the HID event system, not in one device: every mouse that is attached now
/// or later picks them up, while the trackpad keeps its own `HIDTrackpadAcceleration`.
/// Nothing is written to preferences, so a reboot falls back to the system values.
///
/// The per-device `IOHIDServiceClientSetProperty` path refuses the linear flag, which is why
/// this goes through the older event-status handle that still accepts both keys.
enum PointerHID {
    static let accelerationKey = "HIDMouseAcceleration"
    static let linearKey = "HIDUseLinearScalingMouseAcceleration"

    /// 65536 = 1.0 in the HID fixed-point format.
    static let fixedOne = 65536.0

    /// What macOS uses when `com.apple.mouse.scaling` was never set.
    static let systemDefaultSpeed = 45056.0 / fixedOne

    static func speed() -> Double? {
        guard let raw = copyNumber(accelerationKey) else { return nil }
        return raw.doubleValue / fixedOne
    }

    static func isLinear() -> Bool? {
        copyNumber(linearKey).map { $0.intValue != 0 }
    }

    @discardableResult
    static func setSpeed(_ value: Double) -> Bool {
        set(accelerationKey, NSNumber(value: Int((value * fixedOne).rounded())))
    }

    @discardableResult
    static func setLinear(_ value: Bool) -> Bool {
        set(linearKey, NSNumber(value: value ? 1 : 0))
    }

    /// Values System Settings would push again on its own, when the user ever set them there.
    static func preferredSpeed() -> Double? {
        globalPreference("com.apple.mouse.scaling")?.doubleValue
    }

    static func preferredLinear() -> Bool? {
        globalPreference("com.apple.mouse.linear")?.boolValue
    }

    private static func globalPreference(_ key: String) -> NSNumber? {
        CFPreferencesCopyValue(
            key as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) as? NSNumber
    }

    private static func copyNumber(_ key: String) -> NSNumber? {
        withHandle { handle in
            var value: Unmanaged<CFTypeRef>?
            guard IOHIDCopyCFTypeParameter(handle, key as CFString, &value) == KERN_SUCCESS else { return nil }
            return value?.takeRetainedValue() as? NSNumber
        }
    }

    private static func set(_ key: String, _ value: NSNumber) -> Bool {
        withHandle { handle in
            IOHIDSetCFTypeParameter(handle, key as CFString, value) == KERN_SUCCESS
        } ?? false
    }

    private static func withHandle<T>(_ body: (NXEventHandle) -> T?) -> T? {
        let handle = NXOpenEventStatus()
        guard handle != 0 else { return nil }
        defer { NXCloseEventStatus(handle) }
        return body(handle)
    }
}
