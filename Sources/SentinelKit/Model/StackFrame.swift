/// One frame of a stack trace. The server groups and displays by `function`, `filename` and `lineno`;
/// the addresses are kept for symbolication. `package` is the path of the binary the frame belongs to.
public struct StackFrame: Hashable, Sendable, Encodable {

    // MARK: - Public Properties

    public var function: String?

    public var filename: String?

    public var lineNumber: Int?

    public var package: String?

    public var instructionAddress: String?

    public var imageAddress: String?

    public var inApp: Bool?

    // MARK: - Initializer

    public init(
        function: String? = nil,
        filename: String? = nil,
        lineNumber: Int? = nil,
        package: String? = nil,
        instructionAddress: String? = nil,
        imageAddress: String? = nil,
        inApp: Bool? = nil
    ) {
        self.function = function
        self.filename = filename
        self.lineNumber = lineNumber
        self.package = package
        self.instructionAddress = instructionAddress
        self.imageAddress = imageAddress
        self.inApp = inApp
    }

    // MARK: - Coding Keys

    private enum CodingKeys: String, CodingKey {
        case function
        case filename
        case lineNumber = "lineno"
        case package
        case instructionAddress = "instruction_addr"
        case imageAddress = "image_addr"
        case inApp = "in_app"
    }
}
