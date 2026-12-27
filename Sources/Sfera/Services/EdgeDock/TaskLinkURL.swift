// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The link a step of «Фокус» leaves on its event in the «Я» calendar. Events
/// made before Sfera carry Sfera's link, and stay the same step's.
enum TaskLinkURL {
    private static let prefixes = ["sfera://task/", "vorssaint://task/"]

    static func id(in url: URL?) -> String? {
        guard let text = url?.absoluteString, let prefix = prefixes.first(where: text.hasPrefix) else { return nil }
        return String(text.dropFirst(prefix.count))
    }
}
