//
// File: Tools/PublisherLinks/PublisherLinksCheck/main.swift
// Description: Checks the publisher link on a Mac (DigiScope/PublisherLinks.swift, operator 2026-12-29): the address is
//              the confirmed applications page, a valid https URL on the live site, the log text names the screen and nothing else, About opens it as a link
//              with its VoiceOver label (Czech reviewed), and every other copy of the address says the same thing
//              (Android's PublisherLinks.kt and the two manual pages), so swapping in the final address cannot leave a
//              stale copy behind. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/PublisherLinksCheck Tools/PublisherLinks/PublisherLinksCheck/main.swift \
//                     DigiScope/PublisherLinks.swift
//              Run:   /tmp/PublisherLinksCheck <repo root>   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, publisherlink)
// Created: 2026-12-29
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: String) {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail)"); failures += 1 }
}

let address = PublisherLinks.appsPageAddress
let url = PublisherLinks.appsPage
check("address parses", url != nil, address)
check("address is https", url?.scheme == "https", address)
// The confirmed address (SearchingFool Publishing 2026-12-29): the live site's applications index, never the test site.
check("address is the confirmed applications page", address == "https://searchingfool.com/apps/", address)
check("address is not a test site", !(url?.host ?? "").contains("staging") && !(url?.host ?? "").contains("test"), address)
check("address has a host", !(url?.host ?? "").isEmpty, address)
check("address has no spaces, query or fragment", !address.contains(" ") && url?.query == nil && url?.fragment == nil, address)
check("log text names the screen only", PublisherLinks.logText(screen: "About, remote") == "publisher page opened (About, remote)",
      PublisherLinks.logText(screen: "About, remote"))

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath
func read(_ path: String) -> String {
    (try? String(contentsOfFile: "\(root)/\(path)", encoding: .utf8)) ?? ""
}

let about = read("DigiScope/AboutView.swift")
check("About opens the publisher page", about.contains("PublisherLinks.appsPage") && about.contains("openURL(url)"),
      "DigiScope/AboutView.swift")
check("About: link look and trait", about.contains(".foregroundStyle(.themeAction)") && about.contains(".accessibilityAddTraits(.isLink)"),
      "DigiScope/AboutView.swift")
check("About: VoiceOver label", about.contains("\"SearchingFool Publishing, opens the website\""), "DigiScope/AboutView.swift")
check("About: logs the opening", about.contains("PublisherLinks.logText(screen:"), "DigiScope/AboutView.swift")

let catalog = read("DigiScope/Localizable.xcstrings")
if let data = catalog.data(using: .utf8),
   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
   let strings = json["strings"] as? [String: Any],
   let entry = strings["SearchingFool Publishing, opens the website"] as? [String: Any],
   let cs = ((entry["localizations"] as? [String: Any])?["cs"] as? [String: Any])?["stringUnit"] as? [String: Any] {
    check("Czech VoiceOver label reviewed", cs["state"] as? String == "translated", "\(cs)")
} else {
    check("Czech VoiceOver label", false, "missing in DigiScope/Localizable.xcstrings")
}

// The same address everywhere else it is written.
let quoted = "\"\(address)\""
check("Android constant matches",
      read("android/app/src/main/java/com/searchingfool/justscope/PublisherLinks.kt").contains(quoted),
      "android/app/src/main/java/com/searchingfool/justscope/PublisherLinks.kt does not hold \(quoted)")
for lang in ["en", "cs"] {
    let page = "android/app/src/main/assets/manual/manual-\(lang).html"
    check("manual-\(lang) links the same page", read(page).contains("href=\(quoted)"), "\(page) has no href=\(quoted)")
}

print(failures == 0 ? "PublisherLinksCheck: all passed" : "PublisherLinksCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
