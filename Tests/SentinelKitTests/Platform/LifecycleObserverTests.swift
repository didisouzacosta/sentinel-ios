import Foundation
import Testing
@testable import SentinelKit

@Suite("Lifecycle observer")
struct LifecycleObserverTests {

    // MARK: - Helpers

    private static let background = Notification.Name("LifecycleObserverTests.background")

    private static let active = Notification.Name("LifecycleObserverTests.active")

    private static let terminate = Notification.Name("LifecycleObserverTests.terminate")

    /// Observes a private center, so nothing reaches the app's real notifications.
    private func observe(
        tasks: FakeBackgroundTasks,
        probe: FlushProbe,
        terminationTimeout: TimeInterval = 5
    ) -> NotificationCenter {
        let center = NotificationCenter()
        let events = LifecycleEvents(
            center: center,
            didEnterBackground: Self.background,
            didBecomeActive: Self.active,
            willTerminate: Self.terminate,
            terminationTimeout: terminationTimeout,
            backgroundTasks: tasks
        )

        LifecycleObserver.observe(
            events,
            flush: { await probe.flush() },
            triggerFlush: { Task { await probe.trigger() } }
        )
        return center
    }

    /// Posts from a Dispatch thread, as AppKit posts from the main thread: the observer blocks that thread while the
    /// flush runs, and blocking a test's own thread could starve the pool the flush needs.
    private func postOffThePool(_ name: Notification.Name, to center: NotificationCenter) async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                center.post(name: name, object: nil)
                continuation.resume()
            }
        }
    }

    // MARK: - Background

    @Test("going to the background flushes and holds background time until the flush ends")
    func background() async {
        let tasks = FakeBackgroundTasks()
        let probe = FlushProbe()
        let center = observe(tasks: tasks, probe: probe)

        center.post(name: Self.background, object: nil)
        await probe.wait(flushes: 1)

        #expect(await tasks.log == ["begin SentinelKit.flush #1"])

        await probe.open()
        await tasks.waitForEnds(1)

        #expect(await tasks.log == ["begin SentinelKit.flush #1", "end #1"])
    }

    @Test("a second trip to the background asks for time again while the first flush is still running")
    func overlapping() async {
        let tasks = FakeBackgroundTasks()
        let probe = FlushProbe()
        let center = observe(tasks: tasks, probe: probe)

        center.post(name: Self.background, object: nil)
        center.post(name: Self.background, object: nil)
        await probe.wait(flushes: 2)

        #expect(await tasks.log == ["begin SentinelKit.flush #1", "begin SentinelKit.flush #2"])

        await probe.open()
        await tasks.waitForEnds(2)
    }

    @Test("without background time the flush still runs")
    func refused() async {
        let tasks = FakeBackgroundTasks(grantsTime: false)
        let probe = FlushProbe()
        let center = observe(tasks: tasks, probe: probe)

        await probe.open()
        center.post(name: Self.background, object: nil)
        await probe.wait(flushes: 1)

        #expect(await tasks.log == ["refused SentinelKit.flush"])
    }

    // MARK: - Foreground

    @Test("becoming active starts a send without asking for background time")
    func active() async {
        let tasks = FakeBackgroundTasks()
        let probe = FlushProbe()
        let center = observe(tasks: tasks, probe: probe)

        center.post(name: Self.active, object: nil)
        await probe.wait(triggers: 1)

        #expect(await probe.flushes == 0)
        #expect(await tasks.log.isEmpty)
    }

    // MARK: - Termination

    @Test("quitting holds the notification until the send ends, so the queue goes out before the process exits")
    func terminateWaitsForFlush() async {
        let tasks = FakeBackgroundTasks()
        let probe = FlushProbe()
        let center = observe(tasks: tasks, probe: probe)

        await probe.open()
        await postOffThePool(Self.terminate, to: center)

        #expect(await probe.finished == 1)
        #expect(await tasks.log.isEmpty)
    }

    @Test("quitting waits at most the timeout for a send that hangs")
    func terminateTimesOut() async {
        let probe = FlushProbe()
        let center = observe(tasks: FakeBackgroundTasks(), probe: probe, terminationTimeout: 0.2)
        let start = Date()

        await postOffThePool(Self.terminate, to: center)

        let elapsed = Date().timeIntervalSince(start)

        #expect(elapsed >= 0.2)
        #expect(elapsed < 3)
        #expect(await probe.finished == 0)

        await probe.open()
        await probe.wait(flushes: 1)
    }
}
