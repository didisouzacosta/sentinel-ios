import Foundation
import Testing
@testable import SentinelKit

/// What the engine does with each event on its way to the queue: the capture's own tags and extras, and the app's
/// `beforeSend`.
@Suite("Sentinel client events")
struct SentinelClientEventTests {

    // MARK: - Helpers

    private func makeClient(
        in directory: URL,
        http: any HTTPClient,
        consent: ConsentPolicy = .notRequired,
        beforeSend: (@Sendable (Event) -> Event?)? = nil
    ) throws -> Harness {
        var options = Options()
        options.consent = consent
        options.beforeSend = beforeSend

        let store = EventStore(directory: directory)
        let consentStore = TestConsentStore(.unknown)
        let client = try SentinelClient(
            dsn: DSN("https://pk@sentinel.example.com/1"),
            options: options,
            httpClient: http,
            store: store,
            consentStore: consentStore,
            contexts: Contexts(),
            stackTraceBuilder: StackTraceBuilder(isInApp: { _ in false })
        )

        return Harness(client: client, store: store, consentStore: consentStore)
    }

    private func metricKitDelivery(_ name: String) throws -> MetricKitDelivery {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))

        return try MetricKitDelivery(json: Data(contentsOf: url))
    }

    private func sentEvent(_ request: URLRequest?) throws -> [String: Any] {
        let body = try #require(request?.httpBody)
        let text = try #require(String(bytes: body, encoding: .utf8))
        let eventLine = try #require(text.components(separatedBy: "\n").dropFirst(2).first)

        return try #require(try JSONSerialization.jsonObject(with: Data(eventLine.utf8)) as? [String: Any])
    }

    // MARK: - Event Attributes

    @Test("a capture sends the tags and extras given with it, over the custom parameters")
    func eventAttributes() async throws {
        try await withTemporaryDirectory { directory in
            let http = FakeHTTPClient(.status(200))
            let harness = try makeClient(in: directory, http: http)

            await harness.client.setCustom("plan", "pro")
            await harness.client.capture(
                message: "cleanup_partial_failure",
                level: .warning,
                attributes: EventAttributes(tags: ["result": "failure"], extras: ["failed_count": "3"])
            )
            await harness.client.flush()

            let event = try await sentEvent(http.requests.first)

            #expect(event["level"] as? String == "warning")
            #expect(event["tags"] as? [String: String] == ["plan": "pro", "result": "failure"])
            #expect(event["extra"] as? [String: String] == ["failed_count": "3"])
        }
    }

    // MARK: - Before Send

    @Test("beforeSend rewrites an event before it is stored, so the original text never reaches disk or network")
    func beforeSendRewrites() async throws {
        try await withTemporaryDirectory { directory in
            let http = FakeHTTPClient(.status(200))
            let harness = try makeClient(in: directory, http: http, consent: .required) { event in
                var event = event

                event.message = event.message?.replacingOccurrences(of: "/Users/ana", with: "~")
                return event
            }

            await harness.client.capture(message: "Opened /Users/ana/Library", level: .info)

            let stored = try #require(try await harness.store.pending().first)
            let text = try String(contentsOf: stored.url, encoding: .utf8)

            #expect(text.contains("Opened ~/Library"))
            #expect(!text.contains("/Users/ana"))

            await harness.client.grantConsent()
            await harness.client.flush()

            #expect(try await sentEvent(http.requests.first)["message"] as? String == "Opened ~/Library")
        }
    }

    @Test("an event beforeSend drops is neither stored nor sent")
    func beforeSendDrops() async throws {
        try await withTemporaryDirectory { directory in
            let http = FakeHTTPClient(.status(200))
            let harness = try makeClient(in: directory, http: http) { event in
                event.level == .debug ? nil : event
            }

            await harness.client.capture(message: "noise", level: .debug)
            await harness.client.capture(error: PaymentError.cardDeclined, addresses: [])
            await harness.client.flush()

            #expect(try await harness.store.pending().isEmpty)
            #expect(await http.requests.count == 1)
            #expect(try await sentEvent(http.requests.first)["level"] as? String == "error")
        }
    }

    @Test("beforeSend also sees the native crashes MetricKit reports")
    func beforeSendMetricKit() async throws {
        try await withTemporaryDirectory { directory in
            let http = FakeHTTPClient(.status(200))
            let harness = try makeClient(in: directory, http: http) { event in
                var event = event

                event.tags = ["seen_by": "beforeSend"]
                return event
            }

            try await harness.client.processMetricKitPayloads([metricKitDelivery("metrickit-bad-access")])
            await harness.client.flush()

            let requests = await http.requests

            #expect(!requests.isEmpty)

            for request in requests {
                let event = try sentEvent(request)

                #expect(event["level"] as? String == "fatal")
                #expect(event["tags"] as? [String: String] == ["seen_by": "beforeSend"])
            }
        }
    }

    // MARK: - Doubles

    /// Owns the per-test consent suite and removes it when the test ends.
    private final class Harness: Sendable {

        // MARK: - Properties

        let client: SentinelClient

        let store: EventStore

        let consentStore: TestConsentStore

        // MARK: - Lifecycle

        init(client: SentinelClient, store: EventStore, consentStore: TestConsentStore) {
            self.client = client
            self.store = store
            self.consentStore = consentStore
        }

        deinit {
            consentStore.removeSuite()
        }
    }

    private enum PaymentError: Error {
        case cardDeclined
    }
}
