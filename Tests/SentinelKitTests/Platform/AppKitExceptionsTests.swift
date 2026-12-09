#if os(macOS)
    import AppKit
    import Foundation
    import Testing
    @testable import SentinelKit

    @Suite("AppKit exceptions")
    struct AppKitExceptionsTests {

        // MARK: - Helpers

        /// A private defaults suite, removed when the test ends, so the test process's own defaults stay untouched.
        private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
            let name = "SentinelKitTests.AppKit.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: name) ?? .standard

            defer {
                defaults.removePersistentDomain(forName: name)
            }

            try body(defaults)
        }

        // MARK: - Crash on Exceptions

        @Test("turns on NSApplicationCrashOnExceptions as a registered default, which the app can still turn off")
        func registersCrashOnExceptions() {
            withDefaults { defaults in
                AppKitExceptions.registerCrashOnExceptions(in: defaults)

                #expect(defaults.bool(forKey: AppKitExceptions.crashOnExceptionsKey))

                defaults.set(false, forKey: AppKitExceptions.crashOnExceptionsKey)

                #expect(!defaults.bool(forKey: AppKitExceptions.crashOnExceptionsKey))
            }
        }

        // MARK: - Install

        /// Replacing `-[NSApplication reportException:]` froze a real app's event handling (CleanerXcode 1.1.1), even
        /// with the replacement never called. `install()` must leave every AppKit method alone.
        @Test("install registers the default and leaves NSApplication.reportException(_:) as AppKit implements it")
        func installReplacesNoAppKitMethod() throws {
            let selector = #selector(NSApplication.reportException(_:))
            let method = try #require(class_getInstanceMethod(NSApplication.self, selector))
            let before = method_getImplementation(method)

            AppKitExceptions.install()

            let after = method_getImplementation(method)
            let registered = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain)

            #expect(after == before)
            // `before` is read in this test, so a hook another test installed earlier in the same process would make
            // both match; the implementation must also still live in AppKit's binary.
            #expect(ExceptionCrashHandler.isInAppKit(UnsafeRawPointer(after)))
            #expect(registered[AppKitExceptions.crashOnExceptionsKey] as? Bool == true)
        }
    }
#endif
