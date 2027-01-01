// "There is a new version": the only thing that ever takes Glow online, off until someone turns it on or presses Check now.
// It is one question to GitHub, at most once a day, when Glow opens or the Mac wakes up. Nothing is downloaded or installed, and of
// the answer only the version's number is kept.
import AppKit
import SwiftUI

/// Three numbers, and nothing else: what comes from outside ends up in a link and in the menu.
struct Version: Comparable, CustomStringConvertible {
    let numbers: [Int]
    init?(_ s: String) {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ (1...5).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        numbers = parts.compactMap { Int($0) }
    }
    /// As a release is tagged: v0.2.1.
    init?(tag: String) { guard tag.hasPrefix("v") else { return nil }; self.init(String(tag.dropFirst())) }
    /// From GitHub's answer about the latest release.
    init?(answer: Data?) {
        guard let answer, let all = try? JSONSerialization.jsonObject(with: answer) as? [String: Any], let tag = all["tag_name"] as? String else { return nil }
        self.init(tag: tag)
    }
    static func < (a: Version, b: Version) -> Bool { a.numbers.lexicographicallyPrecedes(b.numbers) }
    var description: String { numbers.map(String.init).joined(separator: ".") }
}

@MainActor final class Updates: ObservableObject {
    enum Said: Equatable { case asking, newest, newer(Version), failed }
    typealias Ask = (_ patient: Bool, _ done: @escaping @MainActor (Data?) -> Void) -> Void
    nonisolated static let key = "checkUpdates"
    nonisolated static let brew = "brew update && brew upgrade --cask glow"
    nonisolated static let day = 86400.0
    static let shared = Updates(own: Version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""),
                                read: { P.defaults.object(forKey: $0) }, write: { P.defaults.set($1, forKey: $0) }, ask: GitHub.ask)

    let own: Version?
    @Published private(set) var said: Said?              // the answer to Check now
    private let read: (String) -> Any?, write: (String, Any?) -> Void, ask: Ask

    init(own: Version?, read: @escaping (String) -> Any?, write: @escaping (String, Any?) -> Void, ask: @escaping Ask) {
        self.own = own; self.read = read; self.write = write; self.ask = ask
    }

    private var isOn: Bool { read(Self.key) as? Bool ?? false }

    /// The newer version, for the menu. Once it is installed this is nothing again.
    var news: Version? {
        guard isOn, let own, let v = (read("updateFound") as? String).flatMap(Version.init(_:)), v > own else { return nil }
        return v
    }

    /// Glow opened or the Mac woke up. A try that fails counts as the day's, and nobody hears of it.
    func check(now: Date = Date()) {
        guard isOn, own != nil else { return }
        let last = read("updateAsked") as? Double ?? 0, time = now.timeIntervalSince1970
        guard time - last >= Self.day || time < last else { return }         // after it if the clock was set back
        write("updateAsked", time)
        ask(true) { if self.isOn { self.heard($0) } }
    }

    /// Someone pressed the button, and it says what came of it.
    func checkNow(now: Date = Date()) {
        guard said != .asking else { return }
        said = .asking
        write("updateAsked", now.timeIntervalSince1970)
        ask(false) { self.said = self.heard($0) }
    }

    @discardableResult private func heard(_ answer: Data?) -> Said {
        guard let own, let v = Version(answer: answer) else { return .failed }
        write("updateFound", v > own ? v.description : nil)
        return v > own ? .newer(v) : .newest
    }

    // MARK: getting it

    nonisolated static func page(_ v: Version) -> URL { URL(string: "https://github.com/anpapag1/Glow/releases/tag/v\(v)")! }
    nonisolated static func fromHomebrew(_ exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> Bool {
        ["/opt/homebrew", "/usr/local"].contains { exists($0 + "/Caskroom/glow") }
    }
    /// Copies Homebrew's command, or opens the release's page.
    static func get(_ v: Version) { if fromHomebrew() { copyText(brew) } else { NSWorkspace.shared.open(page(v)) } }
}

/// The question itself.
enum GitHub {
    static let latest = URL(string: "https://api.github.com/repos/anpapag1/Glow/releases/latest")!
    static var request: URLRequest {
        var r = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.httpShouldHandleCookies = false
        r.setValue("Glow", forHTTPHeaderField: "User-Agent")                 // without these two macOS adds its own version, and your languages
        r.setValue("en", forHTTPHeaderField: "Accept-Language")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        return r
    }
    /// A redirect may only lead to GitHub's own API, as it does for a repository that was renamed.
    static func allows(_ url: URL?) -> Bool { url?.scheme == "https" && url?.host == latest.host }

    #if TOOLS
    /// Tests and pictures never go online.
    static let ask: Updates.Ask = { _, done in MainActor.assumeIsolated { done(nil) } }
    #else
    /// A patient one waits up to a minute for the network, which takes a moment to be back after sleep.
    static let ask: Updates.Ask = { patient, done in
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil; c.urlCache = nil; c.urlCredentialStorage = nil
        c.waitsForConnectivity = patient; c.timeoutIntervalForResource = patient ? 60 : 20
        let session = URLSession(configuration: c, delegate: Stay(), delegateQueue: .main)
        session.dataTask(with: request) { data, response, _ in
            let fine = (response as? HTTPURLResponse)?.statusCode == 200
            MainActor.assumeIsolated { done(fine ? data : nil) }
        }.resume()
        session.finishTasksAndInvalidate()
    }
    private final class Stay: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(GitHub.allows(newRequest.url) ? newRequest : nil)
        }
    }
    #endif
}

// MARK: in the settings

/// The switch, for the welcome and for General.
struct UpdatesSwitch: View {
    @AppStorage(Updates.key) private var on = false
    var body: some View {
        SwitchRow(title: t("Να μαθαίνω για νέες εκδόσεις", "Tell me about new versions"),
                  note: t("Ρωτά το GitHub το πολύ μία φορά τη μέρα. Δεν κατεβάζει τίποτα", "Asks GitHub at most once a day. Downloads nothing"), on: $on)
    }
}

struct UpdatesPanel: View {
    @ObservedObject private var updates = Updates.shared
    private let homebrew = Updates.fromHomebrew()

    var body: some View {
        Panel {
            UpdatesSwitch()
            PanelLine()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("Έκδοση \(updates.own?.description ?? "–")", "Version \(updates.own?.description ?? "–")")).font(.system(size: 13))
                    if let answer { Text(answer).font(.system(size: 11)).foregroundStyle(updates.said == .failed ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)) }
                }
                Spacer()
                if case .newer(let v)? = updates.said {
                    if homebrew { CopyLink(title: t("Αντιγραφή εντολής Homebrew", "Copy Homebrew's command"), text: Updates.brew) }
                    else { Button(t("Άνοιγμα σελίδας", "Open its page")) { Updates.get(v) }.controlSize(.small) }
                }
                Button(t("Έλεγχος τώρα", "Check now")) { updates.checkNow() }.controlSize(.small).disabled(updates.said == .asking)
            }
            .frame(minHeight: 54)
        }
    }

    private var answer: String? {
        switch updates.said {
        case nil: nil
        case .asking: t("Ρωτάω το GitHub…", "Asking GitHub…")
        case .newest: t("Έχεις την τελευταία", "You have the latest one")
        case .newer(let v): t("Υπάρχει η \(v)", "\(v) is out")
        case .failed: t("Δεν πήρα απάντηση από το GitHub. Δοκίμασε αργότερα", "No answer from GitHub. Try again later")
        }
    }
}
