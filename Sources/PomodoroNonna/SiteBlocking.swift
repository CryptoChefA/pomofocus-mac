import Foundation

/// Which sites are blocked during a focus block, and whether a page is one of them.
/// An entry is a site ("youtube.com"), which covers its subdomains, or a site and a path
/// ("reddit.com/r/all"), which covers that page and everything under it.
enum SiteBlocking {
    static let suggestions = ["youtube.com", "instagram.com", "tiktok.com", "x.com", "reddit.com",
                              "facebook.com", "netflix.com", "twitch.tv"]

    /// Tidies what someone typed: no scheme, no www., no trailing slash, lower case.
    /// Nil if it isn't a site.
    static func normalize(_ typed: String) -> String? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for scheme in ["https://", "http://"] where text.hasPrefix(scheme) { text.removeFirst(scheme.count) }
        if let query = text.firstIndex(where: { $0 == "?" || $0 == "#" }) { text = String(text[..<query]) }
        while text.hasSuffix("/") { text.removeLast() }
        if text.hasPrefix("www.") { text.removeFirst(4) }
        let host = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? ""
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
        guard host.contains("."), !host.hasPrefix("."), !host.hasSuffix("."), !host.contains(".."),
              host.unicodeScalars.allSatisfy(allowed.contains), !text.contains(" ") else { return nil }
        return text
    }

    /// The entry that blocks `url`, if any. Only web pages are checked.
    static func match(_ url: URL, in entries: [String]) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let path = url.path.lowercased()
        for entry in entries {
            let parts = entry.split(separator: "/", maxSplits: 1)
            guard let siteHost = parts.first.map(String.init) else { continue }
            guard host == siteHost || host.hasSuffix("." + siteHost) else { continue }
            guard parts.count == 2 else { return entry }
            let prefix = "/" + parts[1]
            if path == prefix || path.hasPrefix(prefix + "/") { return entry }
        }
        return nil
    }

    /// The page a blocked tab goes to: the Pomofocus site, with the site and the block's
    /// end after the #, so they stay in the browser.
    static func blockedPage(site: String, until: Date?) -> URL {
        var fragment = "site=" + (site.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: ".-"))) ?? "")
        if let until { fragment += "&until=\(Int(until.timeIntervalSince1970))" }
        return URL(string: "https://cryptochefa.github.io/pomofocus-mac/blocked/#" + fragment)!
    }

    /// True for the blocked page itself, so it's never sent there again.
    static func isBlockedPage(_ url: URL) -> Bool {
        url.host == "cryptochefa.github.io" && url.path.hasPrefix("/pomofocus-mac/blocked")
    }
}
