#if os(macOS)
    import Foundation
    import ObjectiveC

    /// Runs a block before an Objective-C method that takes one `NSException`, keeping the original implementation.
    ///
    /// Used only for `-[NSApplication reportException:]` (see `AppKitExceptions`), the one place where AppKit hands
    /// over the exceptions it catches in its event loop.
    enum ObjCMethodHook {

        // MARK: - Types

        private typealias Implementation = @convention(c) (AnyObject, Selector, NSException) -> Void

        // MARK: - Type Methods

        /// Replaces the implementation of `selector` in `targetClass` (as found by the runtime, possibly inherited)
        /// with one that calls `hook` and then the original. `false` when the class has no such method. Call it once
        /// per method: each call adds another hook. An inherited method is replaced where it is defined, so every
        /// subclass sees the hook, except a subclass that overrides the method without calling `super`.
        static func runBefore(
            _ selector: Selector,
            in targetClass: AnyClass,
            hook: @escaping (AnyObject, NSException) -> Void
        ) -> Bool {
            guard let method = class_getInstanceMethod(targetClass, selector) else {
                return false
            }

            let original = unsafeBitCast(method_getImplementation(method), to: Implementation.self)
            let replacement: @convention(block) (AnyObject, NSException) -> Void = { receiver, exception in
                hook(receiver, exception)
                original(receiver, selector, exception)
            }

            method_setImplementation(method, imp_implementationWithBlock(replacement))
            return true
        }
    }
#endif
