import Foundation
import SentinelKit
import Testing

/// Uses only the public API (no `@testable`): this file stops compiling if the event view an app's `beforeSend`
/// relies on is no longer public.
@Suite("Public event API")
struct PublicEventTests {

    // MARK: - Helpers

    private static var event: Event {
        var event = Event(level: .fatal, message: "Could not open /Users/ana/Library")

        event.exceptions = [
            ExceptionValue(
                type: "NSRangeException",
                value: "No file at /Users/ana/Desktop/a.txt",
                mechanism: Mechanism(type: "NSException", handled: false),
                frames: [
                    StackFrame(
                        function: "Cleaner.run()",
                        filename: "/Users/ana/Developer/Cleaner.swift",
                        lineNumber: 12,
                        package: "/Users/ana/Applications/Cleaner.app/Contents/MacOS/Cleaner",
                        inApp: true
                    ),
                ]
            ),
        ]
        event.breadcrumbs = [Breadcrumb(category: "cleanup", message: "Removed /Users/ana/tmp", level: .info)]
        event.tags = ["folder": "/Users/ana/Archives"]
        event.extra = ["failed_categories": "derivedData, /Users/ana/x"]
        return event
    }

    private static func scrub(_ text: String) -> String {
        text.replacingOccurrences(of: "/Users/ana", with: "~")
    }

    /// What an app's `beforeSend` does: rewrite every text that may hold a path.
    private static func scrub(_ event: Event) -> Event {
        var event = event

        event.message = event.message.map(scrub)
        event.tags = event.tags?.mapValues(scrub)
        event.extra = event.extra?.mapValues(scrub)
        event.breadcrumbs = event.breadcrumbs?.map { breadcrumb in
            var breadcrumb = breadcrumb

            breadcrumb.message = breadcrumb.message.map(scrub)
            return breadcrumb
        }

        event.exceptions = event.exceptions?.map { exception in
            var exception = exception

            exception.value = exception.value.map(scrub)
            exception.frames = exception.frames?.map { frame in
                var frame = frame

                frame.filename = frame.filename.map(scrub)
                frame.package = frame.package.map(scrub)
                return frame
            }

            return exception
        }

        return event
    }

    // MARK: - Event

    @Test("an app can build an event and rewrite every text in it, as a beforeSend does")
    func rewrite() throws {
        let scrubbed = Self.scrub(Self.event)
        let exception = try #require(scrubbed.exceptions?.first)
        let frame = try #require(exception.frames?.first)

        #expect(scrubbed.level == .fatal)
        #expect(scrubbed.message == "Could not open ~/Library")
        #expect(exception.type == "NSRangeException")
        #expect(exception.value == "No file at ~/Desktop/a.txt")
        #expect(exception.mechanism == Mechanism(type: "NSException", handled: false))
        #expect(frame.filename == "~/Developer/Cleaner.swift")
        #expect(frame.package == "~/Applications/Cleaner.app/Contents/MacOS/Cleaner")
        #expect(frame.function == "Cleaner.run()")
        #expect(frame.lineNumber == 12)
        #expect(frame.inApp == true)
        #expect(scrubbed.breadcrumbs?.first?.message == "Removed ~/tmp")
        #expect(scrubbed.tags == ["folder": "~/Archives"])
        #expect(scrubbed.extra == ["failed_categories": "derivedData, ~/x"])
    }

    @Test("an event without exceptions or frames reads as nil, and setting nil removes them")
    func emptyCollections() {
        var event = Self.event

        #expect(Event(message: "Hi").exceptions == nil)
        #expect(ExceptionValue(type: "E").frames == nil)

        event.exceptions = nil

        #expect(event.exceptions == nil)
    }

    // MARK: - Options

    @Test("beforeSend is an option an app sets with a function")
    func beforeSendOption() throws {
        var options = Options()

        options.beforeSend = Self.scrub

        let hook = try #require(options.beforeSend)

        #expect(hook(Self.event)?.message == "Could not open ~/Library")
    }
}

@Suite("Public capture API")
struct PublicCaptureTests {

    // MARK: - Signatures

    /// Referenced, not called: the live SDK is never touched by the tests.
    @Test("captures take tags and extras that belong to that event only")
    func captureSignatures() {
        let message: (String, Level, [String: String], [String: String]) -> Void =
            Sentinel.capture(message:level:tags:extras:)
        let error: (any Error, [String: String], [String: String]) -> Void = Sentinel.capture(_:tags:extras:)

        _ = (message, error)
    }
}
