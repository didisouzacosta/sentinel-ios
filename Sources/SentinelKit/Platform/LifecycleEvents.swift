import Foundation
#if canImport(UIKit) && os(iOS)
    import UIKit
#elseif os(macOS)
    import AppKit
#endif

/// The app-lifecycle notifications that send the queue, and where background time comes from.
struct LifecycleEvents: Sendable {

    // MARK: - Constants

    /// How long quitting a Mac app may wait for the queue to be sent.
    static let defaultTerminationTimeout: TimeInterval = 2

    // MARK: - Type Properties

    #if canImport(UIKit) && os(iOS)
        static var live: LifecycleEvents {
            LifecycleEvents(
                center: .default,
                didEnterBackground: UIApplication.didEnterBackgroundNotification,
                didBecomeActive: UIApplication.didBecomeActiveNotification,
                backgroundTasks: UIKitBackgroundTasks()
            )
        }
    #elseif os(macOS)
        /// A Mac app is not suspended when it loses focus, so no background time is needed there.
        static var live: LifecycleEvents {
            LifecycleEvents(
                center: .default,
                didEnterBackground: NSApplication.willResignActiveNotification,
                didBecomeActive: NSApplication.didBecomeActiveNotification,
                willTerminate: NSApplication.willTerminateNotification,
                backgroundTasks: NoBackgroundTime()
            )
        }
    #endif

    // MARK: - Properties

    let center: NotificationCenter

    /// Sends the queue with extra background time.
    let didEnterBackground: Notification.Name

    /// Starts sending without waiting.
    let didBecomeActive: Notification.Name

    /// Sends the queue and holds the notification (the process exits right after it) until the send ends or
    /// `terminationTimeout` passes.
    let willTerminate: Notification.Name?

    let terminationTimeout: TimeInterval

    let backgroundTasks: any BackgroundTaskRunning

    // MARK: - Initializer

    init(
        center: NotificationCenter,
        didEnterBackground: Notification.Name,
        didBecomeActive: Notification.Name,
        willTerminate: Notification.Name? = nil,
        terminationTimeout: TimeInterval = defaultTerminationTimeout,
        backgroundTasks: any BackgroundTaskRunning
    ) {
        self.center = center
        self.didEnterBackground = didEnterBackground
        self.didBecomeActive = didBecomeActive
        self.willTerminate = willTerminate
        self.terminationTimeout = terminationTimeout
        self.backgroundTasks = backgroundTasks
    }
}
