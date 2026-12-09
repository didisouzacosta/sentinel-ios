import Foundation

/// Captures uncaught Objective-C exceptions (`NSException`), writes them to disk and then calls the handler the app
/// had before, if any.
///
/// On macOS, creating `NSApplication` replaces whatever handler was installed with AppKit's own, so the hub calls
/// `reinstallIfReplacedByAppKit()` once the app finished launching. Exceptions AppKit catches in its event loop never
/// reach this handler: with `NSApplicationCrashOnExceptions` on (see `AppKitExceptions`) AppKit ends the app itself,
/// and that crash arrives through MetricKit on a later launch.
enum ExceptionCrashHandler {

    // MARK: - Type Properties

    /// Kept up to date by `SentinelClient` (scope, consent); read by the handler while the app crashes.
    static let snapshots = CrashSnapshotStore()

    /// The SDK's handler. A closure that captures nothing becomes one C function, always at the same address, which
    /// tells whether it is the current handler.
    static var handler: CrashSnapshotStore.Handler {
        { exception in
            ExceptionCrashHandler.handle(exception)
        }
    }

    // MARK: - Type Methods

    /// Installs the handler; while it is the current one, later calls do nothing.
    static func install() {
        _ = snapshots.install(handler, current: NSGetUncaughtExceptionHandler) { NSSetUncaughtExceptionHandler($0) }
    }

    /// Puts the handler back if AppKit replaced it (its handler then runs after ours). A handler anyone else installed
    /// later is left in place: it may already call ours, and swapping it would call it twice.
    static func reinstallIfReplacedByAppKit() {
        _ = snapshots.reinstall(
            handler,
            current: NSGetUncaughtExceptionHandler,
            set: { NSSetUncaughtExceptionHandler($0) },
            replaces: { isInAppKit(address(of: $0)) }
        )
    }

    /// Writes the crash, then calls the handler that was current before ours.
    ///
    /// - Parameter store: the snapshot store; tests pass their own instead of the global one.
    static func handle(_ exception: NSException, store: CrashSnapshotStore = snapshots) {
        record(exception, store: store)
        store.previous?(exception)
    }

    /// Writes the crash without calling any other handler; `handle` calls the previous handler afterwards. Only the
    /// first crash of the process is written.
    static func record(_ exception: NSException, store: CrashSnapshotStore = snapshots) {
        guard let snapshot = store.claimCrash() else {
            return
        }

        CrashWriter.write(
            exceptionName: exception.name.rawValue,
            reason: exception.reason ?? "",
            addresses: exception.callStackReturnAddresses.map(\.uintValue),
            snapshot: snapshot
        )
    }

    static func address(of handler: @escaping CrashSnapshotStore.Handler) -> UnsafeRawPointer {
        unsafeBitCast(handler, to: UnsafeRawPointer.self)
    }

    /// Whether `address` lies in the AppKit framework binary.
    static func isInAppKit(_ address: UnsafeRawPointer) -> Bool {
        var info = Dl_info()

        guard dladdr(address, &info) != 0, let path = info.dli_fname else {
            return false
        }

        return String(cString: path).hasSuffix("/AppKit")
    }
}
