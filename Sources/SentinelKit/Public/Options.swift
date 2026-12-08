/// Settings passed to `Sentinel.start(dsn:configure:)`.
public struct Options: Sendable {

    // MARK: - Properties

    /// For example `"production"` or `"debug"`.
    public var environment: String?

    /// Defaults to `<bundle id>@<version>+<build>`.
    public var release: String?

    /// Build number or variant; defaults to nothing.
    public var dist: String?

    /// Defaults to `.required`: nothing is sent until `Sentinel.grantConsent()`.
    public var consent: ConsentPolicy = .required

    /// Last look at every event before it is stored on the device and sent: return it changed (for example, with
    /// file paths replaced by `~`) or `nil` to drop it.
    ///
    /// It runs for captured errors and messages, for native crashes MetricKit reports and, synchronously on the
    /// crashing thread, for uncaught `NSException`s. So keep it fast and self-contained: no locks, no waiting for
    /// the main thread or other work, nothing that can throw an Objective-C exception. An event it drops is gone.
    ///
    /// Return the event you received, changed, or `nil`. A new `Event(...)` built from scratch loses the contexts,
    /// `debug_meta` and SDK details the SDK filled in.
    public var beforeSend: (@Sendable (Event) -> Event?)?

    // MARK: - Initializer

    public init() {}
}
