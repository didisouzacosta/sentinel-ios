/// For platforms where the app keeps running after it leaves the foreground (macOS): never asks for extra time.
struct NoBackgroundTime: BackgroundTaskRunning {

    // MARK: - BackgroundTaskRunning

    func begin(name: String, expiration: @escaping @MainActor @Sendable () -> Void) -> BackgroundTaskID? {
        nil
    }

    func end(_ identifier: BackgroundTaskID) {}
}
