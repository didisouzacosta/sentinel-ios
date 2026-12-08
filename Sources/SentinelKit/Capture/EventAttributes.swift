import Foundation

/// Tags and extras that belong to one capture only. Tags keep the `setCustom` limits. The server stores `extra` as
/// it arrives, so the extras limits are the SDK's own: they keep an envelope small, and 8000 matches the server's
/// cap on a message.
struct EventAttributes: Sendable, Equatable {

    // MARK: - Constants

    static let maxExtras = 50

    static let maxExtraKeyLength = 200

    static let maxExtraValueLength = 8000

    // MARK: - Properties

    /// Applied over the custom parameters with the same limits (`Scope.setCustom`).
    let tags: [String: String]

    let extras: [String: String]

    // MARK: - Initializer

    /// Keys are trimmed and empty keys dropped. With more than `maxExtras` extras, the first keys in alphabetical
    /// order are kept, so the result never depends on dictionary order.
    init(tags: [String: String] = [:], extras: [String: String] = [:]) {
        self.tags = tags

        var kept: [String: String] = [:]

        for (key, value) in extras.sorted(by: { $0.key < $1.key }) {
            let key = String(key.trimmingCharacters(in: .whitespaces).prefix(Self.maxExtraKeyLength))

            guard !key.isEmpty, kept[key] == nil else {
                continue
            }

            guard kept.count < Self.maxExtras else {
                break
            }

            kept[key] = String(value.prefix(Self.maxExtraValueLength))
        }

        self.extras = kept
    }

    // MARK: - Methods

    /// The scope with this capture's tags set over its custom parameters, for this event only.
    func applying(to scope: Scope) -> Scope {
        var scope = scope

        for (key, value) in tags.sorted(by: { $0.key < $1.key }) {
            scope.setCustom(key, value)
        }

        return scope
    }
}
