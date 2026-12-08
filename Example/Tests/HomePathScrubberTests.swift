import Foundation
import SentinelKit
import Testing
@testable import SentinelExample

@Suite("Home path scrubber")
struct HomePathScrubberTests {

    // MARK: - Helpers

    private let scrubber = HomePathScrubber(home: "/Users/ana")

    // MARK: - Text

    @Test("replaces the home folder with ~ and leaves other paths alone")
    func text() {
        #expect(scrubber.scrub(text: "Saved to /Users/ana/Desktop/a.txt") == "Saved to ~/Desktop/a.txt")
        #expect(scrubber.scrub(text: "/Users/anabela/x") == "/Users/anabela/x")
        #expect(scrubber.scrub(text: "/usr/lib/dyld") == "/usr/lib/dyld")
    }

    // MARK: - Event

    @Test("scrubs the message, exceptions, frames, breadcrumbs, tags and extras of an event")
    func event() throws {
        var event = Event(level: .error, message: "Opened /Users/ana/Library")

        event.exceptions = [
            ExceptionValue(
                type: "CocoaError",
                value: "No file /Users/ana/a",
                frames: [StackFrame(filename: "/Users/ana/App.swift", package: "/Users/ana/Apps/App.app/App")]
            ),
        ]
        event.breadcrumbs = [Breadcrumb(message: "Read /Users/ana/b")]
        event.tags = ["folder": "/Users/ana/c"]
        event.extra = ["home": "/Users/ana"]

        let scrubbed = try #require(scrubber.scrub(event))
        let exception = try #require(scrubbed.exceptions?.first)

        #expect(scrubbed.message == "Opened ~/Library")
        #expect(exception.value == "No file ~/a")
        #expect(exception.frames?.first?.filename == "~/App.swift")
        #expect(exception.frames?.first?.package == "~/Apps/App.app/App")
        #expect(scrubbed.breadcrumbs?.first?.message == "Read ~/b")
        #expect(scrubbed.tags == ["folder": "~/c"])
        #expect(scrubbed.extra == ["home": "~"])
    }
}
