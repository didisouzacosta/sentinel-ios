#if os(macOS)
    import Foundation

    /// Uncaught exceptions on macOS, where AppKit catches the ones thrown inside its event loop (a button action, a
    /// menu command) and by default lets the app carry on in an unknown state.
    ///
    /// The SDK turns `NSApplicationCrashOnExceptions` on (as a registered default, which the app can override), so
    /// AppKit ends the app on those exceptions instead. AppKit does that from `-[NSApplication reportException:]`
    /// without calling the uncaught exception handler, so nothing is written at that moment: the crash reaches the SDK
    /// through MetricKit on a later launch (with the exception's name and message when the diagnostic carries
    /// `objectiveCexceptionReason`).
    ///
    /// The SDK does not replace `reportException:`, or any other AppKit method, to record the exception earlier: doing
    /// so froze a real app's event handling even when the replacement was never called. Exceptions outside the event
    /// loop still reach `ExceptionCrashHandler`.
    enum AppKitExceptions {

        // MARK: - Constants

        static let crashOnExceptionsKey = "NSApplicationCrashOnExceptions"

        // MARK: - Type Methods

        /// Turns on `NSApplicationCrashOnExceptions`. Safe to call more than once.
        static func install() {
            registerCrashOnExceptions()
        }

        /// As a registered default: an app that sets the key to `false` itself keeps AppKit's forgiving behavior.
        static func registerCrashOnExceptions(in defaults: UserDefaults = .standard) {
            defaults.register(defaults: [crashOnExceptionsKey: true])
        }
    }
#endif
