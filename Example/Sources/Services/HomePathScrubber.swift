import Foundation
import SentinelKit

/// The example's `beforeSend`: replaces the user's home folder with `~` in every text of an event, so the user name
/// in paths never leaves the device.
struct HomePathScrubber: Sendable {

    // MARK: - Properties

    let home: String

    // MARK: - Initializer

    init(home: String = NSHomeDirectory()) {
        self.home = home
    }

    // MARK: - Methods

    func scrub(_ event: Event) -> Event? {
        var event = event

        event.message = event.message.map(scrub(text:))
        event.tags = event.tags?.mapValues(scrub(text:))
        event.extra = event.extra?.mapValues(scrub(text:))
        event.breadcrumbs = event.breadcrumbs?.map(scrub(_:))
        event.exceptions = event.exceptions?.map(scrub(_:))
        return event
    }

    /// `/Users/ana/x` → `~/x`, but `/Users/anabela/x` stays as it is.
    func scrub(text: String) -> String {
        guard !home.isEmpty else {
            return text
        }

        return text.replacingOccurrences(
            of: NSRegularExpression.escapedPattern(for: home) + #"(?=/|$|\s|")"#,
            with: "~",
            options: .regularExpression
        )
    }

    // MARK: - Private Methods

    private func scrub(_ breadcrumb: Breadcrumb) -> Breadcrumb {
        var breadcrumb = breadcrumb

        breadcrumb.message = breadcrumb.message.map(scrub(text:))
        return breadcrumb
    }

    private func scrub(_ exception: ExceptionValue) -> ExceptionValue {
        var exception = exception

        exception.value = exception.value.map(scrub(text:))
        exception.frames = exception.frames?.map(scrub(_:))
        return exception
    }

    private func scrub(_ frame: StackFrame) -> StackFrame {
        var frame = frame

        frame.filename = frame.filename.map(scrub(text:))
        frame.package = frame.package.map(scrub(text:))
        return frame
    }
}
