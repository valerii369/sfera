// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// In dark mode the system draws a hard black line around a window together
/// with its shadow. Around the glass windows and the hint bubbles it read as a
/// frame. Every window of the app keeps its shadow and only the line goes.
enum WindowOutline {
    /// The private getter AppKit asks for a window's shadow; if it is ever
    /// gone, nothing is replaced and the system's look returns.
    private static let selector = NSSelectorFromString("shadowParameters")
    private typealias Getter = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
    private static var isInstalled = false

    /// Once, before the first window.
    static func install() {
        guard !isInstalled, let method = class_getInstanceMethod(NSWindow.self, selector) else { return }
        isInstalled = true
        let system = unsafeBitCast(method_getImplementation(method), to: Getter.self)
        let ours: @convention(block) (NSWindow) -> NSDictionary? = { window in
            guard let parameters = system(window, selector)?.takeUnretainedValue() as? NSDictionary else { return nil }
            return withoutLines(parameters)
        }
        method_setImplementation(method, imp_implementationWithBlock(ours))
    }

    /// The faint light line inside the black one goes with it: left alone, it
    /// is drawn around the shadow instead of the window.
    static func withoutLines(_ system: NSDictionary) -> NSDictionary {
        let result = NSMutableDictionary(dictionary: system)
        for case let key as String in system.allKeys where key.contains("RimDensity") { result[key] = 0 }
        return result
    }
}
