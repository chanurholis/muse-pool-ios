import LocalAuthentication

/// Face ID / passcode gate. When the device has no passcode there is nothing to lock with,
/// so `canLock` is false and the settings toggle is disabled.
enum AppLock {
    static var canLock: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            Log.security.notice("device owner authentication unavailable")
            return true
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            Log.security.notice("authentication failed or cancelled")
            return false
        }
    }
}
