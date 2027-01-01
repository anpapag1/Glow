#if TOOLS
import Foundation

/// New versions, with made-up answers: nothing here goes online.
extension Tests {
    static func updates() {
        func v(_ s: String) -> Version { Version(s)! }
        check(v("0.10.0") > v("0.9.0") && v("1.0.0") > v("0.99.99") && v("0.2.1") > v("0.2.0"), "versions are compared as text")
        check(!(v("0.2.0") > v("0.2.0")) && v("0.02.0") == v("0.2.0"), "a version is newer than itself")
        for bad in ["", "0.2", "0.2.0.1", "0.2.x", "0.2.-1", "0..2", "0.2.٣", " 0.2.0", "0.2.0-beta", "0.2.999999", "0.2.0/../../x"] { check(Version(bad) == nil && Version(tag: "v" + bad) == nil, "“\(bad)” passes as a version") }
        check(Version(tag: "0.2.0") == nil && Version(tag: "v0.2.0") == v("0.2.0"), "how a release is tagged")

        /// A Glow with settings of its own, and the answer it will get.
        @MainActor final class Made {
            var saved: [String: Any] = [Updates.key: true], answer: String?, asked: [Bool] = [], later = false, waiting: (@MainActor (Data?) -> Void)?
            lazy var it = Updates(own: Version("0.2.0"), read: { self.saved[$0] }, write: { self.saved[$0] = $1 }) { patient, done in
                self.asked.append(patient)
                if self.later { self.waiting = done } else { MainActor.assumeIsolated { done(self.answer.map { Data($0.utf8) }) } }
            }
            init(_ answer: String?) { self.answer = answer }
        }
        func release(_ tag: String) -> String { #"{"tag_name": "\#(tag)", "html_url": "https://elsewhere.example/x", "name": "x"}"# }
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        func after(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }

        let newer = Made(release("v0.10.0"))
        check(newer.it.news == nil, "news before asking")
        newer.it.check(now: t0)
        check(newer.it.news == v("0.10.0") && newer.it.said == nil && newer.asked == [true], "a newer version isn't found")
        check(Set(newer.saved.keys) == [Updates.key, "updateAsked", "updateFound"] && newer.saved["updateFound"] as? String == "0.10.0", "more than the number is kept: \(newer.saved)")
        newer.it.check(now: after(0)); newer.it.check(now: after(23.9))
        check(newer.asked.count == 1, "asks twice in a day")
        newer.it.check(now: after(24))
        check(newer.asked.count == 2, "doesn't ask the next day")
        newer.it.check(now: after(-50))
        check(newer.asked.count == 3, "a clock that was set back keeps it from asking")
        newer.saved[Updates.key] = false
        check(newer.it.news == nil, "news with the switch off")

        for (tag, what) in [("v0.2.0", "the same"), ("v0.1.9", "an older one")] {
            let m = Made(release(tag))
            m.saved["updateFound"] = "0.3.0"                 // one that was taken back
            m.it.check(now: t0)
            check(m.it.news == nil && m.asked.count == 1, "\(what) is news")
            m.it.checkNow(now: t0)
            check(m.it.said == .newest, "\(what), asked for: \(String(describing: m.it.said))")
        }
        for bad in [nil, "", "<html>", "[]", "{}", #"{"tag_name": 3}"#, release("0.3.0"), release("v0.3.0 https://x"), release("v9")] {
            let m = Made(bad); m.saved["updateFound"] = "0.3.0"
            m.it.check(now: t0)
            check(m.it.said == nil && m.it.news == v("0.3.0"), "a broken answer is heard of: \(bad ?? "none")")
            m.it.check(now: after(1))
            check(m.asked.count == 1, "tries again the same day after: \(bad ?? "none")")
            m.it.checkNow(now: after(1))
            check(m.it.said == .failed, "Check now says nothing of: \(bad ?? "none")")
        }

        for off in [nil, false] as [Bool?] {
            let m = Made(release("v0.3.0")); m.saved[Updates.key] = off
            m.it.check(now: t0)
            check(m.asked.isEmpty && m.saved["updateAsked"] == nil, "asks without being allowed to")
            m.it.checkNow(now: t0)
            check(m.asked == [false] && m.it.said == .newer(v("0.3.0")) && m.it.news == nil, "the button with the switch off")
        }
        let late = Made(release("v0.3.0")); late.later = true
        late.it.check(now: t0); late.saved[Updates.key] = false
        late.waiting?(Data(release("v0.3.0").utf8))
        check(late.saved["updateFound"] == nil, "an answer that comes after it was turned off is kept")
        late.it.checkNow(now: t0); late.it.checkNow(now: t0)
        check(late.asked.count == 2 && late.it.said == .asking, "pressing twice asks twice")

        let r = GitHub.request
        check(r.url?.absoluteString == "https://api.github.com/repos/anpapag1/Glow/releases/latest" && r.httpMethod == "GET" && r.httpBody == nil && !r.httpShouldHandleCookies, "what is asked")
        check(r.allHTTPHeaderFields == ["User-Agent": "Glow", "Accept-Language": "en", "Accept": "application/vnd.github+json"], "what is sent: \(r.allHTTPHeaderFields ?? [:])")
        check(GitHub.allows(URL(string: "https://api.github.com/repositories/1/releases/latest")) && !GitHub.allows(URL(string: "http://api.github.com/x")) && !GitHub.allows(URL(string: "https://api.github.com.example/x")) && !GitHub.allows(nil), "where a redirect may lead")
        check(Updates.page(v("0.3.0")).absoluteString == "https://github.com/anpapag1/Glow/releases/tag/v0.3.0", "the page of a release")
        check(Updates.fromHomebrew { $0 == "/opt/homebrew/Caskroom/glow" } && Updates.fromHomebrew { $0 == "/usr/local/Caskroom/glow" } && !Updates.fromHomebrew { _ in false }, "how it was installed")
    }
}
#endif
