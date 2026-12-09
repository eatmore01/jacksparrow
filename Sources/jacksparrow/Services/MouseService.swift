import AppKit

/// Pointer speed and acceleration for every external mouse, plus the system cursor size.
///
/// Leaves the system alone until one of the overrides is on, remembers what was there before,
/// and puts it back when the overrides go off, the feature is disabled or the app quits.
@MainActor
final class MouseService: ObservableObject {
    static let speedRange: ClosedRange<Double> = 0...5

    @Published private(set) var customSpeed = Defaults.bool(MouseService.customSpeedKey, default: false)
    @Published private(set) var speed: Double
    @Published private(set) var disableAcceleration = Defaults.bool(MouseService.linearKey, default: false)
    @Published private(set) var customCursorSize = Defaults.bool(MouseService.customCursorKey, default: false)
    @Published private(set) var cursorSize: Double
    @Published private(set) var lastError: String?

    private static let customSpeedKey = "shliker.pointer.customSpeed"
    private static let speedKey = "shliker.pointer.speed"
    private static let linearKey = "shliker.pointer.linear"
    private static let originalSpeedKey = "shliker.pointer.originalSpeed"
    private static let originalLinearKey = "shliker.pointer.originalLinear"
    private static let customCursorKey = "shliker.pointer.customCursor"
    private static let cursorSizeKey = "shliker.pointer.cursorSize"
    private static let originalCursorKey = "shliker.pointer.originalCursor"
    private static let hasOriginalsKey = "shliker.pointer.hasOriginals"

    private var isActive = false
    private var wakeObserver: NSObjectProtocol?

    init() {
        let fallback = PointerHID.speed() ?? PointerHID.systemDefaultSpeed
        speed = Self.clamp(Defaults.double(Self.speedKey, default: fallback))
        cursorSize = Self.clampCursor(Defaults.double(Self.cursorSizeKey, default: CursorScale.current() ?? 1))
    }

    var cursorSizeAvailable: Bool { CursorScale.isAvailable }

    var cursorSizeLabel: String { String(format: "%.2f×", cursorSize) }

    var isOverriding: Bool { customSpeed || disableAcceleration || customCursorSize }

    var speedLabel: String { String(format: "%.2f", speed) }

    func activate() {
        isActive = true
        observeWake()
        apply()
    }

    func deactivate() {
        isActive = false
        stopObservingWake()
        restoreSystem()
    }

    /// Called on quit: hand the mouse back exactly as it was found.
    func shutdown() {
        guard isActive else { return }
        stopObservingWake()
        restoreSystem()
    }

    func setCustomSpeed(_ value: Bool) {
        guard value != customSpeed else { return }
        if value, !hasOriginals {
            speed = Self.clamp(PointerHID.speed() ?? speed)
            Defaults.set(speed, forKey: Self.speedKey)
        }
        customSpeed = value
        Defaults.set(value, forKey: Self.customSpeedKey)
        apply()
    }

    func setSpeed(_ value: Double) {
        let clamped = Self.clamp((value * 20).rounded() / 20)
        guard clamped != speed else { return }
        speed = clamped
        Defaults.set(clamped, forKey: Self.speedKey)
        guard customSpeed else { return }
        apply()
    }

    func setDisableAcceleration(_ value: Bool) {
        guard value != disableAcceleration else { return }
        disableAcceleration = value
        Defaults.set(value, forKey: Self.linearKey)
        apply()
    }

    func setCustomCursorSize(_ value: Bool) {
        guard value != customCursorSize else { return }
        if value, !hasOriginals {
            cursorSize = Self.clampCursor(CursorScale.current() ?? cursorSize)
            Defaults.set(cursorSize, forKey: Self.cursorSizeKey)
        }
        customCursorSize = value
        Defaults.set(value, forKey: Self.customCursorKey)
        apply()
    }

    func setCursorSize(_ value: Double) {
        let clamped = Self.clampCursor((value * 4).rounded() / 4)
        guard clamped != cursorSize else { return }
        cursorSize = clamped
        Defaults.set(clamped, forKey: Self.cursorSizeKey)
        guard customCursorSize else { return }
        apply()
    }

    func resetToSystem() {
        customSpeed = false
        disableAcceleration = false
        customCursorSize = false
        Defaults.set(false, forKey: Self.customSpeedKey)
        Defaults.set(false, forKey: Self.linearKey)
        Defaults.set(false, forKey: Self.customCursorKey)
        let original = originalSpeed
        let originalCursorSize = originalCursor
        restoreSystem()
        speed = Self.clamp(original)
        cursorSize = Self.clampCursor(originalCursorSize)
        Defaults.set(speed, forKey: Self.speedKey)
        Defaults.set(cursorSize, forKey: Self.cursorSizeKey)
    }

    /// Re-push the overrides: after wake, or when the panel opens and the system may have
    /// reset them (for example after a change in System Settings).
    func reapply() {
        guard isActive, isOverriding else { return }
        apply()
    }

    private func apply() {
        guard isActive else { return }
        guard isOverriding else {
            restoreSystem()
            return
        }
        captureOriginalsIfNeeded()

        let targetSpeed = customSpeed ? speed : originalSpeed
        let targetLinear = disableAcceleration ? true : originalLinear

        var failed: [String] = []
        if PointerHID.speed() != targetSpeed, !PointerHID.setSpeed(targetSpeed) {
            failed.append("speed")
        }
        if PointerHID.isLinear() != targetLinear, !PointerHID.setLinear(targetLinear) {
            failed.append("acceleration")
        }
        let targetCursor = customCursorSize ? cursorSize : originalCursor
        if CursorScale.current() != targetCursor, !CursorScale.set(targetCursor) {
            failed.append("pointer size")
        }
        lastError = failed.isEmpty ? nil : "System refused: \(failed.joined(separator: ", "))"
    }

    private func restoreSystem() {
        guard hasOriginals else { return }
        PointerHID.setSpeed(originalSpeed)
        PointerHID.setLinear(originalLinear)
        CursorScale.set(originalCursor)
        UserDefaults.standard.removeObject(forKey: Self.originalSpeedKey)
        UserDefaults.standard.removeObject(forKey: Self.originalCursorKey)
        UserDefaults.standard.removeObject(forKey: Self.originalLinearKey)
        Defaults.set(false, forKey: Self.hasOriginalsKey)
        lastError = nil
    }

    // MARK: - Originals

    /// Saved to disk before the first override, so a crash or force-quit does not make
    /// our own values look like the user's next time.
    private var hasOriginals: Bool { Defaults.bool(Self.hasOriginalsKey, default: false) }

    private var originalSpeed: Double {
        if let preferred = PointerHID.preferredSpeed() { return preferred }
        if hasOriginals { return Defaults.double(Self.originalSpeedKey, default: PointerHID.systemDefaultSpeed) }
        return PointerHID.speed() ?? PointerHID.systemDefaultSpeed
    }

    private var originalLinear: Bool {
        if let preferred = PointerHID.preferredLinear() { return preferred }
        if hasOriginals { return Defaults.bool(Self.originalLinearKey, default: false) }
        return PointerHID.isLinear() ?? false
    }

    private var originalCursor: Double {
        if let preferred = CursorScale.preferred() { return preferred }
        if hasOriginals { return Defaults.double(Self.originalCursorKey, default: 1) }
        return CursorScale.current() ?? 1
    }

    private func captureOriginalsIfNeeded() {
        guard !hasOriginals else { return }
        Defaults.set(CursorScale.current() ?? 1, forKey: Self.originalCursorKey)
        Defaults.set(PointerHID.speed() ?? PointerHID.systemDefaultSpeed, forKey: Self.originalSpeedKey)
        Defaults.set(PointerHID.isLinear() ?? false, forKey: Self.originalLinearKey)
        Defaults.set(true, forKey: Self.hasOriginalsKey)
    }

    // MARK: - Wake

    private func observeWake() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.reapply() }
        }
    }

    private func stopObservingWake() {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        wakeObserver = nil
    }

    private static func clamp(_ value: Double) -> Double {
        min(max(value, speedRange.lowerBound), speedRange.upperBound)
    }

    private static func clampCursor(_ value: Double) -> Double {
        min(max(value, CursorScale.range.lowerBound), CursorScale.range.upperBound)
    }
}
