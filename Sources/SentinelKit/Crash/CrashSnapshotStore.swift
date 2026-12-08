import Foundation

/// Holds the latest `CrashSnapshot` for the uncaught-exception handler.
///
/// Bridge: `NSSetUncaughtExceptionHandler` takes a C function that cannot capture context and runs synchronously on
/// the crashing thread, so it cannot await an actor. This box is the only shared mutable state in the SDK. Invariant
/// that makes it safe: every read and write of `snapshot`, `previousHandler` and the flags happens inside `lock`,
/// and the values stored are immutable `Sendable` values (or a C function pointer), so nothing escapes the lock
/// mutably.
final class CrashSnapshotStore: @unchecked Sendable {

    // MARK: - Types

    /// An uncaught exception handler as `NSGetUncaughtExceptionHandler` returns it: a C function pointer.
    typealias Handler = @convention(c) (NSException) -> Void

    // MARK: - Properties

    private let lock = NSLock()

    private var snapshot: CrashSnapshot?

    private var previousHandler: Handler?

    private var isInstalled = false

    private var hasClaimedCrash = false

    var current: CrashSnapshot? {
        locked { snapshot }
    }

    var previous: Handler? {
        locked { previousHandler }
    }

    // MARK: - Methods

    func update(_ snapshot: CrashSnapshot) {
        locked { self.snapshot = snapshot }
    }

    /// The snapshot to write a crash with, only the first time: the process is ending, and one exception can reach
    /// the SDK twice (the uncaught handler chains to AppKit's, which reports it through `reportException:` again).
    func claimCrash() -> CrashSnapshot? {
        locked {
            guard !hasClaimedCrash, let snapshot else {
                return nil
            }

            hasClaimedCrash = true
            return snapshot
        }
    }

    /// Installs `handler` unless it is already the current one; the handler it replaces becomes `previous`.
    /// `false` when nothing changed. Reading and replacing happen under the lock, so two callers cannot both install.
    func install(_ handler: @escaping Handler, current: () -> Handler?, set: (Handler) -> Void) -> Bool {
        lock.lock()

        defer {
            lock.unlock()
        }

        return replace(current(), with: handler, set: set)
    }

    /// Like `install`, but only after a first install and only over a handler `replaces` accepts (AppKit's).
    func reinstall(
        _ handler: @escaping Handler,
        current: () -> Handler?,
        set: (Handler) -> Void,
        replaces: (Handler) -> Bool
    ) -> Bool {
        lock.lock()

        defer {
            lock.unlock()
        }

        guard isInstalled, let existing = current(), replaces(existing) else {
            return false
        }

        return replace(existing, with: handler, set: set)
    }

    // MARK: - Private Methods

    /// Call with `lock` held.
    private func replace(_ existing: Handler?, with handler: @escaping Handler, set: (Handler) -> Void) -> Bool {
        if let existing, ExceptionCrashHandler.address(of: existing) == ExceptionCrashHandler.address(of: handler) {
            return false
        }

        previousHandler = existing
        isInstalled = true
        set(handler)
        return true
    }

    /// `NSLock.withLock` needs iOS 16, so lock and unlock by hand.
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()

        defer {
            lock.unlock()
        }

        return body()
    }
}
