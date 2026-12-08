#if os(macOS)
    import AppKit

    /// Uncaught exceptions on macOS, where AppKit catches the ones thrown inside its event loop (a button action, a
    /// menu command) and by default lets the app carry on in an unknown state.
    ///
    /// With `NSApplicationCrashOnExceptions` on, AppKit crashes the app instead, but it does so from
    /// `-[NSApplication reportException:]` without ever calling the uncaught exception handler. So the SDK turns the
    /// key on (as a registered default, which the app can override) and records the exception from a hook on that
    /// method, right before AppKit crashes. Exceptions outside the event loop still reach `ExceptionCrashHandler`.
    enum AppKitExceptions {

        // MARK: - Constants

        static let crashOnExceptionsKey = "NSApplicationCrashOnExceptions"

        // MARK: - Type Properties

        /// Installs the `reportException:` hook the first time it is read; thread-safe like every static `let`.
        private static let reportExceptionHook: Bool = ObjCMethodHook.runBefore(
            #selector(NSApplication.reportException(_:)),
            in: NSApplication.self
        ) { _, exception in
            report(exception)
        }

        // MARK: - Type Methods

        /// Turns on `NSApplicationCrashOnExceptions` and hooks `reportException:`. Safe to call more than once.
        static func install() {
            registerCrashOnExceptions()

            if !reportExceptionHook {
                Log.sdk.error("NSApplication.reportException(_:) was not found; AppKit exceptions are not recorded.")
            }
        }

        /// As a registered default: an app that sets the key to `false` itself keeps AppKit's forgiving behavior.
        static func registerCrashOnExceptions(in defaults: UserDefaults = .standard) {
            defaults.register(defaults: [crashOnExceptionsKey: true])
        }

        /// Called by AppKit for every exception it caught. With the key on, the app crashes right after this returns,
        /// so the exception is written as a crash; with it off the app goes on and nothing is written.
        static func report(
            _ exception: NSException,
            defaults: UserDefaults = .standard,
            store: CrashSnapshotStore = ExceptionCrashHandler.snapshots
        ) {
            guard defaults.bool(forKey: crashOnExceptionsKey) else {
                return
            }

            ExceptionCrashHandler.record(exception, store: store)
        }
    }
#endif
