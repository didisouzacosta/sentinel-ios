/// How an exception was captured: by the app (`handled: true`) or by a crash handler (`handled: false`).
public struct Mechanism: Hashable, Sendable, Encodable {

    // MARK: - Public Properties

    /// `generic` for captured errors, `NSException` for uncaught exceptions, `mach` or `signal` for native crashes.
    public var type: String

    public var handled: Bool

    // MARK: - Initializer

    public init(type: String, handled: Bool) {
        self.type = type
        self.handled = handled
    }
}
