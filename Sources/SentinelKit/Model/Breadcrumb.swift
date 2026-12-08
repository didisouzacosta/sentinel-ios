import Foundation

/// Something that happened before an event (a tap, a request, a log line).
public struct Breadcrumb: Hashable, Sendable, Encodable {

    // MARK: - Public Properties

    public var timestamp: Date

    public var category: String?

    public var message: String?

    public var level: Level?

    // MARK: - Initializer

    public init(timestamp: Date = Date(), category: String? = nil, message: String? = nil, level: Level? = nil) {
        self.timestamp = timestamp
        self.category = category
        self.message = message
        self.level = level
    }
}
