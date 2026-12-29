//
// File: DigiScope/PublisherLinks.swift
// Description: The publisher's applications page, opened from the "SearchingFool Publishing" notice (About on iPhone,
//              iPad and the Mac). The operator, verbatim (2026-12-29): "the searching fooll publishing notices in about
//              and intros in the apps should show the link to the searching fool publishing applications pages".
//              Address confirmed by SearchingFool Publishing (2026-12-29): their applications index, which lists
//              justScope and links to the other apps. The live site, never the test site. One constant, so a change is
//              one line; Android has the same constant in PublisherLinks.kt. Opening it logs the screen name only
//              ("publisher page opened (About, remote)"). Pure Foundation, so Tools/PublisherLinks/PublisherLinksCheck
//              builds and checks it on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, publisherlink)
// Created: 2026-12-29
//

import Foundation

enum PublisherLinks {
    /// SearchingFool Publishing's applications page (lists justScope and links to the other apps).
    static let appsPageAddress = "https://searchingfool.com/apps/"

    /// The page as a URL; nil only if the address above is ever mistyped (PublisherLinksCheck fails that).
    static var appsPage: URL? { URL(string: appsPageAddress) }

    /// The log line when the page is opened: the screen it was opened from, nothing about the user.
    static func logText(screen: String) -> String { "publisher page opened (\(screen))" }
}
