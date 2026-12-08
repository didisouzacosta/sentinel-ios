/// One exception: its type, message, how it was captured and where it happened.
public struct ExceptionValue: Hashable, Sendable, Encodable {

    // MARK: - Public Properties

    /// For example `NSRangeException`, `EXC_BAD_ACCESS` or the Swift error's type.
    public var type: String

    /// The message: the error's description, the exception's reason or the signal.
    public var value: String?

    public var mechanism: Mechanism?

    /// Frames oldest first (the crashing frame is the last one); `nil` when there is no stack.
    public var frames: [StackFrame]? {
        get {
            stacktrace?.frames
        }

        set {
            stacktrace = newValue.map(Stacktrace.init(frames:))
        }
    }

    // MARK: - Internal Properties

    var stacktrace: Stacktrace?

    // MARK: - Initializers

    public init(type: String, value: String? = nil, mechanism: Mechanism? = nil, frames: [StackFrame]? = nil) {
        self.init(type: type, value: value, mechanism: mechanism, stacktrace: frames.map(Stacktrace.init(frames:)))
    }

    init(type: String, value: String? = nil, mechanism: Mechanism? = nil, stacktrace: Stacktrace?) {
        self.type = type
        self.value = value
        self.mechanism = mechanism
        self.stacktrace = stacktrace
    }

    // MARK: - Coding Keys

    private enum CodingKeys: String, CodingKey {
        case type
        case value
        case mechanism
        case stacktrace
    }
}
