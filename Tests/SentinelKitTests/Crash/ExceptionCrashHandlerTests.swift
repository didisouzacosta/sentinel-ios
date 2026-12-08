import Foundation
import Testing
@testable import SentinelKit

@Suite("Exception crash handler", .serialized)
struct ExceptionCrashHandlerTests {

    // MARK: - Chaining

    @Test("writes the crash and then calls the handler the app had before")
    func chainsPreviousHandler() async throws {
        try await withTemporaryDirectory { directory in
            let store = CrashSnapshotStore()

            try? FileManager.default.removeItem(atPath: PreviousHandlerProbe.path)
            store.update(
                CrashSnapshot(
                    location: QueueLocation(directory: directory, capacity: 10),
                    options: Options(),
                    contexts: Contexts(),
                    scope: Scope(),
                    consentAllowsCapture: true,
                    stackTraceBuilder: StackTraceBuilder(isInApp: { _ in false })
                )
            )
            _ = store.install(
                ExceptionCrashHandler.handler,
                current: { { _ in FileManager.default.createFile(atPath: PreviousHandlerProbe.path, contents: nil) } },
                set: { _ in }
            )

            ExceptionCrashHandler.handle(
                NSException(name: .rangeException, reason: "index 5 beyond bounds", userInfo: nil),
                store: store
            )

            let pending = try await EventStore(directory: directory).pending()

            #expect(pending.count == 1)
            #expect(FileManager.default.fileExists(atPath: PreviousHandlerProbe.path))

            try? FileManager.default.removeItem(atPath: PreviousHandlerProbe.path)
        }
    }

    @Test("installs once: while ours is the current handler, installing again changes nothing")
    func installsOnce() {
        let store = CrashSnapshotStore()
        let appHandler: CrashSnapshotStore.Handler = { _ in }

        var current: CrashSnapshotStore.Handler? = appHandler

        #expect(store.install(ExceptionCrashHandler.handler, current: { current }, set: { current = $0 }))
        #expect(isSame(current, ExceptionCrashHandler.handler))
        #expect(isSame(store.previous, appHandler))
        #expect(!store.install(ExceptionCrashHandler.handler, current: { current }, set: { current = $0 }))
        #expect(isSame(store.previous, appHandler))
    }

    @Test("puts the handler back when AppKit replaced it, and calls AppKit's after ours")
    func reinstallsOverAppKit() {
        let store = CrashSnapshotStore()
        let appKitHandler: CrashSnapshotStore.Handler = { _ in }

        var current: CrashSnapshotStore.Handler?

        #expect(!reinstall(in: store, current: &current, overAppKit: true))

        _ = store.install(ExceptionCrashHandler.handler, current: { current }, set: { current = $0 })
        current = appKitHandler

        #expect(reinstall(in: store, current: &current, overAppKit: true))
        #expect(isSame(current, ExceptionCrashHandler.handler))
        #expect(isSame(store.previous, appKitHandler))
        #expect(!reinstall(in: store, current: &current, overAppKit: true))
    }

    @Test("leaves alone a handler someone other than AppKit installed later")
    func keepsOtherHandlers() {
        let store = CrashSnapshotStore()
        let laterHandler: CrashSnapshotStore.Handler = { _ in }

        var current: CrashSnapshotStore.Handler?

        _ = store.install(ExceptionCrashHandler.handler, current: { current }, set: { current = $0 })
        current = laterHandler

        #expect(!reinstall(in: store, current: &current, overAppKit: false))
        #expect(isSame(current, laterHandler))
    }

    @Test("records an exception AppKit is about to crash on without calling the previous uncaught handler")
    func recordsWithoutChaining() async throws {
        try await withTemporaryDirectory { directory in
            let store = CrashSnapshotStore()

            try? FileManager.default.removeItem(atPath: PreviousHandlerProbe.path)
            store.update(snapshot(in: directory))
            _ = store.install(
                ExceptionCrashHandler.handler,
                current: { { _ in FileManager.default.createFile(atPath: PreviousHandlerProbe.path, contents: nil) } },
                set: { _ in }
            )

            ExceptionCrashHandler.record(
                NSException(name: .internalInconsistencyException, reason: "bad state", userInfo: nil),
                store: store
            )

            let pending = try await EventStore(directory: directory).pending()

            #expect(pending.count == 1)
            #expect(!FileManager.default.fileExists(atPath: PreviousHandlerProbe.path))
        }
    }

    @Test("writes one crash per process, even when AppKit's handler reports the same exception again")
    func recordsOnce() async throws {
        try await withTemporaryDirectory { directory in
            let store = CrashSnapshotStore()
            let exception = NSException(name: .rangeException, reason: "index 5 beyond bounds", userInfo: nil)

            store.update(snapshot(in: directory))

            ExceptionCrashHandler.record(exception, store: store)
            ExceptionCrashHandler.record(exception, store: store)

            let pending = try await EventStore(directory: directory).pending()

            #expect(pending.count == 1)
        }
    }

    #if os(macOS)
        @Test("recognizes code that lives in AppKit (NSBeep stands in for its uncaught handler, which is not exported)")
        func recognizesAppKit() throws {
            let appKitFunction = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "NSBeep"))

            #expect(ExceptionCrashHandler.isInAppKit(UnsafeRawPointer(appKitFunction)))
            #expect(!ExceptionCrashHandler.isInAppKit(ExceptionCrashHandler.address(of: ExceptionCrashHandler.handler)))
        }
    #endif

    // MARK: - Helpers

    /// Reinstalls over `current`, telling the store whether that handler is AppKit's.
    private func reinstall(
        in store: CrashSnapshotStore,
        current: inout CrashSnapshotStore.Handler?,
        overAppKit: Bool
    ) -> Bool {
        store.reinstall(
            ExceptionCrashHandler.handler,
            current: { current },
            set: { current = $0 },
            replaces: { _ in overAppKit }
        )
    }

    private func isSame(_ lhs: CrashSnapshotStore.Handler?, _ rhs: @escaping CrashSnapshotStore.Handler) -> Bool {
        lhs.map(ExceptionCrashHandler.address(of:)) == ExceptionCrashHandler.address(of: rhs)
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

    // MARK: - Probe

    /// A C handler cannot capture context, so the previous handler signals through a known file.
    private enum PreviousHandlerProbe {
        static let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("SentinelKitTests-previous-handler-\(ProcessInfo.processInfo.processIdentifier)")
            .path
    }
}
