// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// The dashboard by voice: open it, go to a place in it, step back, close.
/// It only shows; what stands on it is made up so far.
extension JarvisBridge {
    private static var dashboard: DashboardService { DashboardService.shared }

    /// `panel/open page=dashboard`, with `at=` for a place in it.
    static func dashboardOpen(_ query: [String: String], done: @escaping (Outcome) -> Void) {
        guard EdgeDockService.shared.isOn else { return done(.failure("the side panel is off")) }
        var place: String?
        if let raw = query["at"] {
            guard let known = DashboardRules.place(raw) else {
                return done(.failure("at= is a place such as ig, ig/2 or ig/all-0; empty for the overview"))
            }
            place = known
        }
        dashboard.open(at: place) { found in
            if found { return done(.success(["opened": "dashboard", "at": place ?? dashboard.place, "sample": true])) }
            done(.failure(dashboard.isOpen ? "there is no such place on the dashboard" : "the dashboard did not open"))
        }
    }

    static func dashboardStatus() -> Outcome {
        .success(["open": dashboard.isOpen, "at": dashboard.place, "sample": true])
    }

    static func dashboardBack() -> Outcome {
        guard dashboard.isOpen else { return .failure("the dashboard is not open") }
        dashboard.back()
        return .success(["back": true])
    }

    static func dashboardClose() -> Outcome {
        let was = dashboard.isOpen
        dashboard.close()
        return .success(["closed": was])
    }
}
