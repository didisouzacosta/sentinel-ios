import Foundation

/// Sends the queue when the app goes to the background (holding background time until the send ends), when it
/// becomes active again and, on macOS, when it quits.
enum LifecycleObserver {

    // MARK: - Type Methods

    /// Registers the observers for the life of the process: the app uses the default center, which is never released.
    /// The blocks capture only the background-task runner, never the center.
    ///
    /// The background task begins synchronously inside the notification, before the system can suspend the app, and
    /// each notification gets its own task, so a slow earlier send never delays the next request for time.
    static func observe(
        _ events: LifecycleEvents,
        flush: @escaping @Sendable () async -> Void,
        triggerFlush: @escaping @Sendable () -> Void
    ) {
        let backgroundTasks = events.backgroundTasks

        _ = events.center.addObserver(forName: events.didEnterBackground, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let time = BackgroundTime(runner: backgroundTasks)

                time.begin()
                Task { @MainActor in
                    await flush()
                    time.end()
                }
            }
        }

        _ = events.center.addObserver(forName: events.didBecomeActive, object: nil, queue: .main) { _ in
            triggerFlush()
        }

        if let willTerminate = events.willTerminate {
            let timeout = events.terminationTimeout

            // No queue: the block runs on the posting thread (AppKit's main thread), which exits once it returns.
            _ = events.center.addObserver(forName: willTerminate, object: nil, queue: nil) { _ in
                flushBeforeExit(flush, timeout: timeout)
            }
        }
    }

    /// Blocks the calling thread until `flush` ends or `timeout` passes.
    ///
    /// Bridge: the process exits as soon as the termination notification returns, so the only way to let the send
    /// finish is to wait for it synchronously. This function is nonisolated, so the task runs on the global executor
    /// (`@concurrent` would say so, but needs Swift 6.2 and the package supports 6.0), and the SDK's send path never
    /// needs the main thread, so waiting on the main thread cannot deadlock; the timeout bounds how long quitting can
    /// take when the network is slow.
    private static func flushBeforeExit(_ flush: @escaping @Sendable () async -> Void, timeout: TimeInterval) {
        let done = DispatchSemaphore(value: 0)

        Task {
            await flush()
            done.signal()
        }

        _ = done.wait(timeout: .now() + timeout)
    }
}
