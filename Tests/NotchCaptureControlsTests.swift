// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

extension NotchPresentationRefreshContract {
    /// Production presentation and timer bodies, with an inert window and clock.
    /// Pointer locations are values only; no events or windows reach the desktop.
    static func captureControlsChecks(_ suite: TestSuite) {
        DispatchQueue.main = NotchScreenRefreshContract.Scheduler()
        NSEvent.mouseLocation = .zero
        NSEvent.monitorRemovals = 0
        defer {
            DispatchQueue.main = NotchScreenRefreshContract.Scheduler()
            NSEvent.mouseLocation = .zero
            NSEvent.monitorRemovals = 0
        }
        func pointer(_ service: Service, inside: Bool) -> CGPoint {
            inside ? CGPoint(x: service.geometry.screen.midX, y: service.geometry.screen.maxY - 1) : .zero
        }
        /// Presents the controls as a capture does: compact, with a pointer
        /// already resting on them held back until it leaves.
        func begin(pointerInside: Bool = false) -> Service {
            let service = Service()
            NSEvent.mouseLocation = pointer(service, inside: pointerInside)
            service.windowHost?.missionControlDidRestore = { [weak service] in service?.missionControlDidRestore() }
            service.expanded = false
            service.captureControls = CaptureOptions()
            service.captureControlsCollapsed = true
            service.captureControlsMonitors = [1]
            service.refreshPresentation(animated: false)
            service.hoverState.close(pointerInside: service.windowHost?.containsHover(NSEvent.mouseLocation) == true)
            service.updateCaptureControlsClickThrough()
            return service
        }
        func move(_ service: Service, inside: Bool) {
            NSEvent.mouseLocation = pointer(service, inside: inside)
            service.updateCaptureControlsClickThrough()
        }

        // Both previews arrive through presentCapture, as the screenshot
        // preview sends them, so whether one stays until dismissed comes
        // from what it was presented with.
        let persistent = Service()
        var persistentCloseCount = 0
        var persistentClosedAfterTakeover = false
        let persistentShown = persistent.presentCapture(
            id: UUID(), content: true, height: 120, takeFocus: false, closeOnCollapse: true,
            fallback: {}, close: {
                persistentCloseCount += 1
                persistentClosedAfterTakeover = persistent.captureControls != nil
                    && persistent.captureID == nil && persistent.captureContent == nil
                    && persistent.captureClose == nil
            }, hover: { _ in })
        suite.expect(persistentShown && persistent.openedPages.map(\.module) == [.captures]
                     && persistent.openedPages.last?.takeFocus == false,
                     "a preview that stays until dismissed opens the captures page without the keyboard")
        persistent.presentCaptureControls(CaptureOptions(), cancel: {})
        suite.expect(persistentCloseCount == 1 && persistentClosedAfterTakeover,
                     "capture controls detach a persistent preview before closing it after island takeover")
        persistent.endCaptureControls()

        let timed = Service()
        var timedCloseCount = 0
        _ = timed.presentCapture(
            id: UUID(), content: true, height: 120, takeFocus: true, closeOnCollapse: false,
            fallback: {}, close: { timedCloseCount += 1 }, hover: { _ in })
        suite.expect(timed.openedPages.last?.takeFocus == true,
                     "a timed preview that prefers the keyboard asks the island for it")
        timed.presentCaptureControls(CaptureOptions(), cancel: {})
        suite.expect(timedCloseCount == 0 && timed.captureID != nil && timed.captureContent == true,
                     "capture controls leave a timed preview owned by its existing dismissal timer")
        timed.endCaptureControls()

    }
}
