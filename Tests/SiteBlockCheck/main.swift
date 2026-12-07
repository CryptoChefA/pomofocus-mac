import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

check(SiteBlocking.normalize("YouTube.com") == "youtube.com", "lower case")
check(SiteBlocking.normalize("https://www.youtube.com/") == "youtube.com", "scheme, www. and the slash go")
check(SiteBlocking.normalize("  reddit.com/r/all/ ") == "reddit.com/r/all", "a path stays")
check(SiteBlocking.normalize("youtube.com/watch?v=abc") == "youtube.com/watch", "the query goes")
check(SiteBlocking.normalize("youtube") == nil, "a word isn't a site")
check(SiteBlocking.normalize("you tube.com") == nil, "spaces aren't allowed")
check(SiteBlocking.normalize("") == nil, "empty isn't a site")
check(SiteBlocking.normalize(".com") == nil, "a bare ending isn't a site")

let list = ["youtube.com", "reddit.com/r/all", "x.com"]
func blocked(_ string: String) -> String? { SiteBlocking.match(URL(string: string)!, in: list) }
check(blocked("https://www.youtube.com/watch?v=1") == "youtube.com", "the site")
check(blocked("https://m.youtube.com/") == "youtube.com", "a subdomain")
check(blocked("https://notyoutube.com/") == nil, "a different site that ends the same way")
check(blocked("https://youtube.com.example.org/") == nil, "a site with the name in front")
check(blocked("https://reddit.com/r/all") == "reddit.com/r/all", "the page")
check(blocked("https://old.reddit.com/r/all/top") == "reddit.com/r/all", "under the page")
check(blocked("https://reddit.com/r/allergies") == nil, "a page that only starts the same")
check(blocked("https://reddit.com/r/swift") == nil, "the rest of the site")
check(blocked("https://X.com/home") == "x.com", "hosts in capitals")
check(blocked("file:///Users/x/youtube.com") == nil, "files aren't web pages")
check(blocked("about:blank") == nil, "browser pages aren't web pages")

let page = SiteBlocking.blockedPage(site: "youtube.com", until: Date(timeIntervalSince1970: 1_800_000_000))
check(page.absoluteString == "https://cryptochefa.github.io/pomofocus-mac/blocked/#site=youtube.com&until=1800000000", "the blocked page")
check(SiteBlocking.isBlockedPage(page), "is known as the blocked page")
check(SiteBlocking.match(page, in: ["github.io"]) == "github.io" && SiteBlocking.isBlockedPage(page),
      "blocking github.io still leaves the blocked page recognisable")
check(!SiteBlocking.isBlockedPage(URL(string: "https://cryptochefa.github.io/pomofocus-mac/")!), "the rest of the site isn't")
check(SiteBlocking.suggestions.allSatisfy { SiteBlocking.normalize($0) == $0 }, "suggestions are already tidy")

print("Site block checks passed")
