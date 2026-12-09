import Foundation

/// System-wide cursor size, the same thing as Accessibility → Display → Pointer size.
///
/// There is no public API for it, so this resolves the WindowServer (SkyLight) calls at runtime;
/// if they ever disappear the feature reports itself unavailable instead of crashing.
/// The value is global and outlives this process, so callers must put the original back.
enum CursorScale {
    static let range: ClosedRange<Double> = 1...4

    private typealias ConnectionFn = @convention(c) () -> Int32
    private typealias GetFn = @convention(c) (Int32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (Int32, Float) -> Int32

    private struct Symbols {
        let connection: ConnectionFn
        let get: GetFn
        let set: SetFn
    }

    private static let symbols: Symbols? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
              let connection = dlsym(handle, "CGSMainConnectionID"),
              let get = dlsym(handle, "CGSGetCursorScale"),
              let set = dlsym(handle, "CGSSetCursorScale") else { return nil }
        return Symbols(
            connection: unsafeBitCast(connection, to: ConnectionFn.self),
            get: unsafeBitCast(get, to: GetFn.self),
            set: unsafeBitCast(set, to: SetFn.self)
        )
    }()

    static var isAvailable: Bool { symbols != nil }

    static func current() -> Double? {
        guard let symbols else { return nil }
        var value: Float = 0
        guard symbols.get(symbols.connection(), &value) == 0, value > 0 else { return nil }
        return Double(value)
    }

    @discardableResult
    static func set(_ value: Double) -> Bool {
        guard let symbols else { return false }
        return symbols.set(symbols.connection(), Float(value)) == 0
    }

    /// Size chosen in System Settings, when it was ever changed there.
    static func preferred() -> Double? {
        (CFPreferencesCopyAppValue("mouseDriverCursorSize" as CFString, "com.apple.universalaccess" as CFString) as? NSNumber)?
            .doubleValue
    }
}
