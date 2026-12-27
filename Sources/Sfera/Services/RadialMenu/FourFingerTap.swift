// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import IOKit

/// Opens the radial menu from a light four-finger tap on the trackpad. macOS
/// keeps no gesture of its own there. Contacts come from the private
/// MultitouchSupport framework, loaded at run time, so a macOS that changes it
/// only leaves the tap off. Nothing here touches clicks or scrolling.
final class FourFingerTap {
    static let shared = FourFingerTap()

    static let fingers = 4
    /// A longer touch is a rest or a press.
    static let maxDuration: TimeInterval = 0.35
    /// Farther travel, in parts of the pad, is a swipe.
    static let maxMovement: Float = 0.03
    /// A bigger change of the spread is a pinch.
    static let maxSpreadChange: Float = 0.04
    /// Contacts right after typing are the resting hand.
    static let keyboardIdle: TimeInterval = 0.5

    private struct Touch {
        var startedAt: TimeInterval
        var center: (x: Float, y: Float)
        var spread: Float
        var movement: Float = 0
        var spreadChange: Float = 0
    }

    private let lock = NSLock()
    private var touch: Touch?
    /// The touch stopped being a tap; wait for the pad to empty.
    private var spoiled = false

    private var devices: CFArray?
    private var wakeObserver: NSObjectProtocol?
    private var hotplugPort: IONotificationPortRef?
    private var hotplugIterators: [io_iterator_t] = []
    private var isRunning = false

    private init() {
        SessionActivity.shared.onChange { [weak self] _ in self?.syncWithPreferences() }
    }

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        let wanted = AppFeature.radialMenu.isAvailable
            && defaults.bool(forKey: DefaultsKey.radialMenuEnabled)
            && SessionActivity.shared.isActive
            && RadialMenuSupport.decodeProfiles(defaults.data(forKey: DefaultsKey.radialMenuProfiles),
                                                defaults: defaults).contains(where: \.trackpadTap)
        wanted ? start() : suspend()
    }

    func suspend() {
        guard isRunning else { return }
        isRunning = false
        disconnect()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        for iterator in hotplugIterators { IOObjectRelease(iterator) }
        hotplugIterators = []
        if let hotplugPort { IONotificationPortDestroy(hotplugPort) }
        hotplugPort = nil
    }

    private func start() {
        guard !isRunning, Multitouch.available else { return }
        isRunning = true
        connect()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.reconnect() }
        watchTrackpads()
    }

    /// Trackpads come and go across sleep and Bluetooth.
    private func reconnect() {
        guard isRunning else { return }
        disconnect()
        connect()
    }

    private func connect() {
        guard devices == nil, let list = Multitouch.deviceList() else { return }
        devices = list
        for device in Multitouch.pointers(in: list) {
            Multitouch.register(device, fourFingerContact)
            Multitouch.start(device)
        }
    }

    private func disconnect() {
        if let devices {
            for device in Multitouch.pointers(in: devices) {
                Multitouch.stop(device)
                Multitouch.register(device, nil)
            }
        }
        devices = nil
        lock.withLock { touch = nil; spoiled = false }
    }

    private func watchTrackpads() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        IONotificationPortSetDispatchQueue(port, .main)
        hotplugPort = port
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let result = IOServiceAddMatchingNotification(
                port, kind, IOServiceMatching("AppleMultitouchDevice"), { context, iterator in
                    FourFingerTap.drain(iterator)
                    guard let context else { return }
                    Unmanaged<FourFingerTap>.fromOpaque(context).takeUnretainedValue().reconnect()
                }, Unmanaged.passUnretained(self).toOpaque(), &iterator)
            guard result == KERN_SUCCESS else { continue }
            // Reading the current devices arms the notification.
            Self.drain(iterator)
            hotplugIterators.append(iterator)
        }
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let entry = IOIteratorNext(iterator), entry != 0 { IOObjectRelease(entry) }
    }

    /// One frame of contacts, on the framework's own thread.
    fileprivate func contacts(_ count: Int, geometry: @autoclosure () -> (center: (x: Float, y: Float), spread: Float)?) {
        let now = ProcessInfo.processInfo.systemUptime
        let finished: Touch? = lock.withLock {
            if count == 0 {
                defer { touch = nil; spoiled = false }
                return spoiled ? nil : touch
            }
            guard !spoiled else { return nil }
            guard count <= Self.fingers else { spoiled = true; return nil }
            // Fewer fingers are still landing, or already lifting.
            guard count == Self.fingers else { return nil }
            guard let geometry = geometry() else { spoiled = true; return nil }
            if touch == nil {
                touch = Touch(startedAt: now, center: geometry.center, spread: geometry.spread)
            } else if let start = touch {
                touch?.movement = max(start.movement, abs(geometry.center.x - start.center.x),
                                      abs(geometry.center.y - start.center.y))
                touch?.spreadChange = max(start.spreadChange, abs(geometry.spread - start.spread))
            }
            return nil
        }
        guard let finished else { return }
        let duration = now - finished.startedAt
        func since(_ type: CGEventType) -> TimeInterval {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
        }
        guard Self.isTap(duration: duration, movement: finished.movement, spreadChange: finished.spreadChange,
                         sinceButton: min(since(.leftMouseDown), since(.rightMouseDown)),
                         sinceKey: since(.keyDown)) else { return }
        DispatchQueue.main.async { RadialMenuService.shared.toggleFromTrackpad() }
    }

    static func isTap(duration: TimeInterval, movement: Float, spreadChange: Float,
                      sinceButton: TimeInterval, sinceKey: TimeInterval) -> Bool {
        duration > 0 && duration <= maxDuration
            && movement <= maxMovement && spreadChange <= maxSpreadChange
            && sinceButton > duration && sinceKey >= keyboardIdle
    }
}

private func fourFingerContact(_ device: UnsafeMutableRawPointer?, _ touches: UnsafeMutableRawPointer?,
                               _ count: Int32, _ timestamp: Double, _ frame: Int32) -> Int32 {
    FourFingerTap.shared.contacts(Int(count), geometry: Multitouch.geometry(touches, count: Int(count)))
    return 0
}

/// Everything is optional: without the framework or a symbol the tap stays off.
private enum Multitouch {
    typealias Contact = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private static let createList: (@convention(c) () -> Unmanaged<CFArray>?)? = symbol("MTDeviceCreateList")
    private static let registerContact: (@convention(c) (UnsafeMutableRawPointer, Contact?) -> Void)? =
        symbol("MTRegisterContactFrameCallback")
    private static let startDevice: (@convention(c) (UnsafeMutableRawPointer, Int32) -> Void)? = symbol("MTDeviceStart")
    private static let stopDevice: (@convention(c) (UnsafeMutableRawPointer) -> Void)? = symbol("MTDeviceStop")

    static var available: Bool {
        createList != nil && registerContact != nil && startDevice != nil && stopDevice != nil
    }

    static func deviceList() -> CFArray? {
        guard let list = createList?()?.takeRetainedValue(), CFArrayGetCount(list) > 0 else { return nil }
        return list
    }

    static func pointers(in list: CFArray) -> [UnsafeMutableRawPointer] {
        (0..<CFArrayGetCount(list)).compactMap { CFArrayGetValueAtIndex(list, $0).map(UnsafeMutableRawPointer.init(mutating:)) }
    }

    static func register(_ device: UnsafeMutableRawPointer, _ contact: Contact?) { registerContact?(device, contact) }
    static func start(_ device: UnsafeMutableRawPointer) { startDevice?(device, 0) }
    static func stop(_ device: UnsafeMutableRawPointer) { stopDevice?(device) }

    /// A touch record is 96 bytes with the normalized position at 32 and 36.
    /// A value off the pad means the layout changed: report nothing.
    static func geometry(_ touches: UnsafeMutableRawPointer?,
                         count: Int) -> (center: (x: Float, y: Float), spread: Float)? {
        guard let touches, count > 0 else { return nil }
        let points = (0..<count).map { index -> (x: Float, y: Float) in
            let record = touches.advanced(by: index * 96)
            return (record.loadUnaligned(fromByteOffset: 32, as: Float.self),
                    record.loadUnaligned(fromByteOffset: 36, as: Float.self))
        }
        let pad: ClosedRange<Float> = -0.2...1.2
        guard points.allSatisfy({ pad.contains($0.x) && pad.contains($0.y) }) else { return nil }
        let total = Float(count)
        let center = (x: points.reduce(0) { $0 + $1.x } / total, y: points.reduce(0) { $0 + $1.y } / total)
        let spread = points.reduce(Float(0)) { sum, point in
            let dx = point.x - center.x, dy = point.y - center.y
            return sum + (dx * dx + dy * dy).squareRoot()
        } / total
        return (center, spread)
    }

    private static func symbol<T>(_ name: String) -> T? {
        guard let handle, let raw = dlsym(handle, name) else { return nil }
        return unsafeBitCast(raw, to: T.self)
    }
}
