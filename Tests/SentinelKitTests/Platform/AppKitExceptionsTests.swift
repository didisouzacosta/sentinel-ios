#if os(macOS)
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

        private func snapshot(in directory: URL) -> CrashSnapshot {
            CrashSnapshot(
                location: QueueLocation(directory: directory, capacity: 10),
                options: Options(),
                contexts: Contexts(),
                scope: Scope(),
                consentAllowsCapture: true,
                stackTraceBuilder: StackTraceBuilder(isInApp: { _ in false })
            )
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

        // MARK: - Reported Exceptions

        @Test("an exception AppKit reports while crash on exceptions is on is written as a crash")
        func recordsWhenCrashing() async throws {
            try await withTemporaryDirectory { directory in
                let store = CrashSnapshotStore()

                store.update(snapshot(in: directory))

                withDefaults { defaults in
                    defaults.set(true, forKey: AppKitExceptions.crashOnExceptionsKey)
                    AppKitExceptions.report(
                        NSException(name: .rangeException, reason: "index 3 beyond bounds", userInfo: nil),
                        defaults: defaults,
                        store: store
                    )
                }

                let pending = try await EventStore(directory: directory).pending()
                let text = try String(contentsOf: #require(pending.first).url, encoding: .utf8)

                #expect(pending.count == 1)
                #expect(text.contains("\"type\":\"NSRangeException\""))
                #expect(text.contains("\"handled\":false"))
            }
        }

        @Test("with crash on exceptions turned off the app keeps running, so nothing is written")
        func ignoresWhenNotCrashing() async throws {
            try await withTemporaryDirectory { directory in
                let store = CrashSnapshotStore()

                store.update(snapshot(in: directory))

                withDefaults { defaults in
                    defaults.set(false, forKey: AppKitExceptions.crashOnExceptionsKey)
                    AppKitExceptions.report(
                        NSException(name: .rangeException, reason: "ignored", userInfo: nil),
                        defaults: defaults,
                        store: store
                    )
                }

                let pending = try await EventStore(directory: directory).pending()

                #expect(pending.isEmpty)
            }
        }

        // MARK: - Method Hook

        @Test("the hook runs before the original method, which still runs with the same exception")
        func hookRunsBeforeOriginal() {
            let selector = #selector(ReportTarget.reportException(_:))

            #expect(ObjCMethodHook.runBefore(selector, in: ReportTarget.self) { target, exception in
                (target as? ReportTarget)?.calls.append("hook \(exception.name.rawValue)")
            })

            let target = ReportTarget()

            target.reportException(NSException(name: .genericException, reason: nil, userInfo: nil))

            #expect(target.calls == ["hook NSGenericException", "original NSGenericException"])
        }

        @Test("a selector the class does not have is not hooked")
        func missingSelector() {
            #expect(!ObjCMethodHook.runBefore(#selector(ReportTarget.unrelated), in: NSObject.self) { _, _ in })
        }

        // MARK: - Doubles

        /// Stands in for `NSApplication`: a class with a `reportException(_:)` method dispatched by the runtime.
        private final class ReportTarget: NSObject {

            // MARK: - Properties

            var calls: [String] = []

            // MARK: - Methods

            @objc dynamic func reportException(_ exception: NSException) {
                calls.append("original \(exception.name.rawValue)")
            }

            @objc dynamic func unrelated() {}
        }
    }
#endif
