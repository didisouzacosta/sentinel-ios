import Foundation

/// An error, crash or message sent to Sentinel, as `Options.beforeSend` sees it.
///
/// `beforeSend` may change the texts (`message`, each exception's `value` and frames, breadcrumbs, `tags`, `extra`)
/// or return `nil` to drop the event. The app, OS and device contexts, the binary images used for symbolication and
/// the event id are not exposed: they hold no personal data and must stay intact for the server.
///
/// Encodes to the event JSON the Sentinel server accepts: `message` is a plain string, `timestamp` is ISO-8601 and
/// breadcrumbs are a plain array.
///
/// Privacy: there is no user field. Nothing identifying a person is collected automatically; an app that needs
/// it passes it on purpose as a custom parameter or tag.
public struct Event: Sendable, Encodable {

    // MARK: - Public Properties

    public var timestamp: Date

    public var level: Level

    public var message: String?

    /// Tags of this event: the custom parameters (`Sentinel.setCustom`) plus the tags passed to the capture.
    public var tags: [String: String]?

    /// Extra values of this event, passed to the capture. Shown on the event, not indexed like tags.
    public var extra: [String: String]?

    /// The latest breadcrumbs at the time of the capture, oldest first.
    public var breadcrumbs: [Breadcrumb]?

    /// Overrides how the server groups the event into issues.
    public var fingerprint: [String]?

    public var release: String?

    public var environment: String?

    public var dist: String?

    /// The exceptions of an error or crash, the first being the one that titles the issue; `nil` for a message.
    public var exceptions: [ExceptionValue]? {
        get {
            exception?.values
        }

        set {
            exception = newValue.map(ExceptionList.init(values:))
        }
    }

    // MARK: - Internal Properties

    let eventID: EventID

    let platform = "cocoa"

    var exception: ExceptionList?

    var contexts: Contexts?

    var debugMeta: DebugMeta?

    var sdk: SDKInfo

    // MARK: - Initializers

    public init(timestamp: Date = Date(), level: Level = .error, message: String? = nil) {
        self.init(eventID: EventID(), timestamp: timestamp, level: level, message: message)
    }

    init(
        eventID: EventID,
        timestamp: Date = Date(),
        level: Level = .error,
        message: String? = nil,
        sdk: SDKInfo = .current
    ) {
        self.eventID = eventID
        self.timestamp = timestamp
        self.level = level
        self.message = message
        self.sdk = sdk
    }

    // MARK: - Coding Keys

    private enum CodingKeys: String, CodingKey {

        // MARK: - Keys

        case eventID = "event_id"
        case platform
        case timestamp
        case level
        case message
        case exception
        case release
        case environment
        case dist
        case tags
        case extra
        case breadcrumbs
        case contexts
        case debugMeta = "debug_meta"
        case fingerprint
        case sdk
    }
}
