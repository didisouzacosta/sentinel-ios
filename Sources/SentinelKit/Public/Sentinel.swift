import Foundation

/// SentinelKit's whole public API.
///
/// ```swift
/// Sentinel.start(dsn: "https://<key>@sentinel.adrianosouzacosta.com.br/<id>")
/// Sentinel.grantConsent()            // after informing the user (default policy)
/// Sentinel.capture(error)
/// ```
///
/// Every call returns immediately; the work happens in the background, in the order of the calls.
public enum Sentinel {

    // MARK: - Properties

    private static let hub = SentinelHub.live

    // MARK: - Setup

    /// Starts the SDK once, at launch. An invalid DSN leaves it off (see the system log).
    public static func start(dsn: String, configure: (inout Options) -> Void = { _ in }) {
        var options = Options()

        configure(&options)

        if options.release == nil {
            options.release = AppInfo(bundle: .main).release
        }

        hub.send(.start(dsn: dsn, options: options))
    }

    // MARK: - Capture

    /// Sends an error with the stack of the place that called it.
    ///
    /// - Parameters:
    ///   - tags: tags of this event only, over the custom parameters (`setCustom`); keys up to 32 characters and
    ///     values up to 200, as the server indexes them.
    ///   - extras: extra values of this event only, shown on the event but not indexed (up to 50 keys, values up to
    ///     8000 characters). Use them for long texts that do not fit in a tag. No personal data.
    public static func capture(_ error: any Error, tags: [String: String] = [:], extras: [String: String] = [:]) {
        hub.send(
            .captureError(
                error,
                addresses: StackTraceBuilder.currentAddresses(),
                EventAttributes(tags: tags, extras: extras)
            )
        )
    }

    /// Sends a message. `tags` and `extras` belong to this event only, as in `capture(_:tags:extras:)`.
    public static func capture(
        message: String,
        level: Level = .info,
        tags: [String: String] = [:],
        extras: [String: String] = [:]
    ) {
        hub.send(.captureMessage(message, level, EventAttributes(tags: tags, extras: extras)))
    }

    /// Records something that happened, attached to the next events (the last 50 are kept). No personal data.
    public static func addBreadcrumb(category: String? = nil, message: String, level: Level = .info) {
        hub.send(.breadcrumb(Breadcrumb(category: category, message: message, level: level)))
    }

    /// Custom parameter sent with every event as a tag; `nil` removes it. Prefer internal ids to e-mails or names.
    public static func setCustom(_ key: String, _ value: String?) {
        hub.send(.custom(key, value))
    }

    // MARK: - Consent

    /// The user was informed and agreed: events waiting on the device are sent. Remembered between launches.
    public static func grantConsent() {
        hub.send(.grantConsent)
    }

    /// Deletes everything waiting on the device and stops capturing. Remembered between launches.
    public static func revokeConsent() {
        hub.send(.revokeConsent)
    }

    // MARK: - Delivery

    /// Waits until the queue was sent (or delivery had to stop). Not needed in normal use.
    public static func flush() async {
        await withCheckedContinuation { continuation in
            hub.send(.flush(continuation))
        }
    }
}
