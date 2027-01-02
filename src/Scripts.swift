// Scripts that say when a rule plays. Somebody writes one, usually an AI, and nothing of it runs until the person has
// pressed Allow in Glow's settings. Allowing is for that exact text: a changed one asks again. It stays running while a
// rule that is on waits for it, and writes “on” when what it waits for begins and “off” when it ends.
import AppKit
import CryptoKit

struct Script: Codable, Equatable, Identifiable {
    var id: String, name: String, about: String, code: String

    static let most = 20, longest = 20_000, lines = 400
    /// Of all that the person is shown: a new name or description asks again too.
    var hash: String { SHA256.hash(data: Data([name, about, code].joined(separator: "\u{0}").utf8)).map { String(format: "%02x", $0) }.joined() }

    /// Only text that reads the way it runs: nothing invisible, nothing that passes for a space and isn't one, and nothing
    /// that turns a line round on the screen. A shell takes “#” after any of those for a word, not for a comment.
    static func readable(_ s: String, lines: Bool) -> Bool {
        var letter = false, marks = 0                // accents go on letters, and not in piles
        for c in s.unicodeScalars {
            if c == " " || (lines && (c == "\n" || c == "\t")) { letter = false; marks = 0; continue }
            let p = c.properties
            switch p.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .spaceSeparator, .unassigned, .privateUse, .surrogate: return false
            case .nonspacingMark, .spacingMark, .enclosingMark:
                marks += 1
                if !letter || marks > 2 { return false }
            default: letter = p.isAlphabetic; marks = 0
            }
            // Nothing to see though not called a space, or written from right to left.
            if p.isDefaultIgnorableCodePoint || c.value == 0x2800 || [0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF].contains(where: { $0.contains(c.value) }) { return false }
        }
        return true
    }

    /// As it is kept, or what is wrong with it.
    static func make(id: String, name: String, about: String, code: String) throws -> Script {
        func wrong(_ el: String, _ en: String) -> Problem { Problem(el, en) }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines), about = about.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = code.replacingOccurrences(of: "\r\n", with: "\n")
        guard id.range(of: "^[a-z0-9][a-z0-9-]{0,39}$", options: .regularExpression) != nil, !id.hasSuffix("\n") else { throw wrong("Το id θέλει μικρά λατινικά, αριθμούς και παύλες.", "An id takes lowercase letters, digits and dashes.") }
        guard (1...60).contains(name.count), name.utf8.count <= 240, readable(name, lines: false) else { throw wrong("Το όνομα θέλει 1 έως 60 απλούς χαρακτήρες σε μία γραμμή.", "The name takes 1 to 60 plain characters on one line.") }
        guard (1...200).contains(about.count), about.utf8.count <= 800, readable(about, lines: false) else { throw wrong("Η περιγραφή θέλει 1 έως 200 απλούς χαρακτήρες σε μία γραμμή.", "The description takes 1 to 200 plain characters on one line.") }
        guard !code.isEmpty, code.utf8.count <= longest, code.split(separator: "\n", omittingEmptySubsequences: false).count <= lines else { throw wrong("Το script θέλει έως \(Self.lines) γραμμές και \(longest / 1000) KB.", "A script takes up to \(Self.lines) lines and \(longest / 1000) KB.") }
        guard readable(code, lines: true) else { throw wrong("Μόνο κανονικό κείμενο: τίποτα που δεν φαίνεται, ασυνήθιστα κενά ή γραφή από δεξιά.", "Plain text only: nothing that can't be seen, no unusual spaces, no right-to-left letters.") }
        if code.hasPrefix("#!"), interpreter(code).first?.hasPrefix("/") != true { throw wrong("Μετά το #! θέλει πλήρη διαδρομή, π.χ. #!/bin/zsh.", "After #! comes a full path, such as #!/bin/zsh.") }
        return Script(id: id, name: name, about: about, code: code)
    }

    /// What reads it: as its first line says, the way the system would split it, or else zsh.
    static func interpreter(_ code: String) -> [String] {
        guard code.hasPrefix("#!") else { return ["/bin/zsh"] }
        return code.dropFirst(2).prefix { $0 != "\n" }.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
    }
}

/// Cuts what comes through a pipe into lines. Only the pipe's own queue touches it.
private final class Lines: @unchecked Sendable {
    private var rest = Data(), since = Date(), bytes = 0
    /// nil when far more comes than anybody would read, with or without ends of line.
    func take(_ more: Data) -> [String]? {
        if Date().timeIntervalSince(since) > 10 { since = Date(); bytes = 0 }
        bytes += more.count
        if bytes > ScriptProcess.most { return nil }
        rest.append(more)
        var found: [String] = [], from = rest.startIndex
        while found.count <= ScriptProcess.burst, let end = rest[from...].firstIndex(of: 10) {          // more at once is a flood whatever follows
            found.append(String(decoding: rest[from..<end].prefix(500), as: UTF8.self))
            from = rest.index(after: end)
        }
        rest = Data(rest[from...])
        if rest.count > 4000 { rest = Data() }
        return found
    }
}

/// One script while it runs, in a process group of its own. A small watcher in the same group ends all of it if Glow goes
/// away without saying so: it waits for Glow's end of a pipe to close, and being asked to end doesn't stop it waiting.
final class ScriptProcess: @unchecked Sendable {
    let pid: pid_t
    private let hold: FileHandle, out: FileHandle, err: FileHandle
    private var ended = false
    private let lock = NSLock()

    private static let wrapper = "exec 3<&0 </dev/null; ( trap '' TERM; exec >/dev/null 2>&1; read -r _ <&3; kill -KILL 0 ) & exec 3<&-; exec \"$@\""

    /// `line` gets what it writes, one line at a time, with whether it was an error; `flood` means it writes too much to
    /// read; `exit` is called once, with its status.
    @MainActor init?(_ arguments: [String], environment: [String: String], folder: String,
                     flood: @escaping @MainActor () -> Void = {},
                     line: @escaping @MainActor (String, Bool) -> Void, exit: @escaping @MainActor (Int32) -> Void) {
        func pipe() -> (read: Int32, write: Int32)? {
            var f: [Int32] = [0, 0]
            guard Darwin.pipe(&f) == 0 else { return nil }
            f.forEach { _ = fcntl($0, F_SETFD, FD_CLOEXEC) }
            return (f[0], f[1])
        }
        guard let input = pipe(), let output = pipe(), let errors = pipe() else { return nil }
        var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions); posix_spawnattr_init(&attributes)
        defer { posix_spawn_file_actions_destroy(&actions); posix_spawnattr_destroy(&attributes) }
        posix_spawn_file_actions_adddup2(&actions, input.read, 0)
        posix_spawn_file_actions_adddup2(&actions, output.write, 1)
        posix_spawn_file_actions_adddup2(&actions, errors.write, 2)
        posix_spawn_file_actions_addchdir_np(&actions, folder)
        var all = sigset_t(), none = sigset_t(); sigfillset(&all); sigemptyset(&none)
        posix_spawnattr_setsigdefault(&attributes, &all); posix_spawnattr_setsigmask(&attributes, &none)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))
        posix_spawnattr_setpgroup(&attributes, 0)
        let argv = (["/bin/sh", "-c", Self.wrapper, "glow"] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var child: pid_t = 0
        let failed = posix_spawn(&child, "/bin/sh", &actions, &attributes, argv, envp)
        close(input.read); close(output.write); close(errors.write)
        guard failed == 0 else { close(input.write); close(output.read); close(errors.read); return nil }
        pid = child
        hold = FileHandle(fileDescriptor: input.write, closeOnDealloc: true)
        out = FileHandle(fileDescriptor: output.read, closeOnDealloc: true)
        err = FileHandle(fileDescriptor: errors.read, closeOnDealloc: true)
        for (handle, isError) in [(out, false), (err, true)] {
            let rest = Lines()
            handle.readabilityHandler = { h in
                let more = h.availableData
                guard !more.isEmpty else { h.readabilityHandler = nil; return }
                guard let found = rest.take(more) else { h.readabilityHandler = nil; DispatchQueue.main.async { MainActor.assumeIsolated { flood() } }; return }
                guard !found.isEmpty else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { found.forEach { line($0, isError) } } }
            }
        }
        Thread.detachNewThread { [weak self] in
            var status: Int32 = 0
            while waitpid(child, &status, 0) < 0, errno == EINTR {}
            self?.over()
            kill(-child, SIGKILL)                                    // the watcher, and whatever it left behind
            // A moment for its last words to arrive.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { MainActor.assumeIsolated { exit(status) } }
        }
    }

    static let burst = 1000, most = 256_000            // lines and bytes in ten seconds

    private func over() { lock.lock(); ended = true; lock.unlock() }

    /// Asks it and everything it started to end, and a second later makes them.
    func stop() {
        out.readabilityHandler = nil; err.readabilityHandler = nil
        lock.lock(); let gone = ended; lock.unlock()
        guard !gone else { return }
        let group = pid, first = Self.family(of: group)
        kill(-group, SIGTERM); first.forEach { _ = kill($0, SIGTERM) }
        // Held on to until then: letting go of its pipe would have the watcher end it at once.
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
            let last = Set(first).union(Self.family(of: group))
            kill(-group, SIGKILL); last.forEach { _ = kill($0, SIGKILL) }
            withExtendedLifetime(self) {}
        }
    }

    /// For when Glow itself is about to end and there is no second to wait.
    func end() {
        lock.lock(); let gone = ended; lock.unlock()
        if !gone { Self.family(of: pid).forEach { _ = kill($0, SIGKILL) } }
        kill(-pid, SIGKILL)
    }

    private static func pids(_ type: Int32, _ of: pid_t) -> [pid_t] {
        var ids = [pid_t](repeating: 0, count: 512)
        let bytes = proc_listpids(UInt32(type), UInt32(of), &ids, Int32(ids.count * MemoryLayout<pid_t>.size))
        return bytes > 0 ? ids.prefix(Int(bytes) / MemoryLayout<pid_t>.size).filter { $0 > 1 } : []
    }

    /// Its group, and whatever came from it and left the group. Only while the parents are there to be asked.
    private static func family(of root: pid_t) -> [pid_t] {
        var found = Set(pids(PROC_PGRP_ONLY, root)).union([root]), ask = Array(found)
        while let next = ask.popLast() {
            for child in pids(PROC_PPID_ONLY, next) where !found.contains(child) { found.insert(child); ask.append(child) }
        }
        return found.filter { $0 != getpid() }
    }

    /// Seconds of processor time the group has had, counting what its ended commands had.
    var used: Double {
        var base = mach_timebase_info_data_t(); mach_timebase_info(&base)
        var ticks: UInt64 = 0
        for id in Self.pids(PROC_PGRP_ONLY, pid) {
            var info = rusage_info_v4()
            let ok = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(id, RUSAGE_INFO_V4, $0) } }
            if ok == 0 { ticks &+= info.ri_user_time &+ info.ri_system_time &+ info.ri_child_user_time &+ info.ri_child_system_time }
        }
        return Double(ticks) * Double(base.numer) / Double(base.denom) / 1e9
    }
}

/// The scripts there are, which of them the person allowed, and the ones that run. Only the app runs them: an AI's tools
/// work in a process of their own, which saves and reads and nothing else.
@MainActor final class Scripts: ObservableObject {
    static let shared = Scripts()

    struct Status: Codable, Equatable {
        enum State: String, Codable { case running, failed }
        var state = State.running
        var said: Bool?, at: Date?           // the last “on” or “off”, and when
        var error: String?                   // why it gave up
        var notes: [String] = []             // anything else it wrote
        var cpu: Double?, heavy: Bool?       // percent of one core over the last minute
    }

    @Published private(set) var all: [Script] = []
    @Published private(set) var allowed: [String: String] = [:]
    @Published private(set) var status: [String: Status] = [:]
    /// Only the running app turns this on.
    var live = false
    /// What a script says goes to the rules; the tests listen in instead.
    var said: @MainActor (_ id: String, _ on: Bool) -> Void = { Senses.shared.app(.script, $0, $1) }
    var delay = 2.0, window = 60.0, falls = 3

    private struct Running { let process: ScriptProcess?, hash: String; var on = false }
    private var running: [String: Running] = [:], fell: [String: [Date]] = [:], failed: [String: String] = [:]
    private var samples: [String: [(at: Date, used: Double)]] = [:], flood: [String: (since: Date, lines: Int)] = [:]
    private var meter: Timer?, writing = false

    private init() {
        read()
        #if TOOLS
        status = Self.reported                 // for a picture of it while it runs
        #endif
    }

    private static func saved() -> [Script] {
        struct Maybe: Decodable { let script: Script?; init(from d: Decoder) throws { script = try? Script(from: d) } }
        let all = P.defaults.string(forKey: "scripts").flatMap { try? JSONDecoder().decode([Maybe].self, from: Data($0.utf8)) } ?? []
        return all.compactMap(\.script)
    }

    private func read() {
        let now = Self.saved(), yes = P.defaults.dictionary(forKey: "scriptsAllowed") as? [String: String] ?? [:]
        if now != all { all = now }
        if yes != allowed { allowed = yes }
    }

    func reload() { P.defaults.synchronize(); read() }

    func script(_ id: String) -> Script? { all.first { $0.id == id } }
    func isAllowed(_ id: String) -> Bool { script(id).map { allowed[id] == $0.hash } ?? false }
    /// It was allowed once, and the text is another one now.
    func changed(_ id: String) -> Bool { allowed[id] != nil && script(id) != nil && !isAllowed(id) }
    /// Those the person hasn't allowed as they are.
    var waiting: [Script] { all.filter { !isAllowed($0.id) } }

    private func keep(_ now: [Script]) {
        all = now
        P.defaults.set((try? JSONEncoder().encode(now)).map { String(decoding: $0, as: UTF8.self) }, forKey: "scripts")
    }

    /// The app and an AI's tools are separate processes, and each writes the whole list: one of them at a time.
    private func change(_ work: () throws -> Void) rethrows {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Glow")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = open(folder.appendingPathComponent("scripts.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        if file >= 0 { flock(file, LOCK_EX) }
        defer { if file >= 0 { close(file) } }
        reload()
        try work()
        P.defaults.synchronize()
    }

    /// Adds one, or with `replace` puts it in place of the one with its id. Saving never allows anything.
    func save(_ s: Script, replace: Bool) throws {
        try change {
            if let i = all.firstIndex(where: { $0.id == s.id }) {
                guard replace else { throw Problem("Υπάρχει ήδη script με id «\(s.id)».", "There is already a script with the id “\(s.id)”. Use another id, or replace: true.") }
                var n = all; n[i] = s; keep(n)
            } else {
                guard all.count < Script.most else { throw Problem("Έως \(Script.most) scripts.", "No more than \(Script.most) scripts.") }
                keep(all + [s])
            }
        }
        sync()
    }

    func remove(_ id: String) {
        change { keep(all.filter { $0.id != id }) }
        forbid(id)
        status[id] = nil; write()
        Rules.shared.objectWillChange.send()
    }

    /// The person pressed Allow under this text. If it has changed since it was shown, nothing is allowed.
    func allow(_ id: String, hash: String) {
        reload()
        guard script(id)?.hash == hash else { return }
        failed[id] = nil; fell[id] = nil; resting.remove(id)
        allowed[id] = hash
        P.defaults.set(allowed, forKey: "scriptsAllowed")
        sync()
    }

    func forbid(_ id: String) {
        allowed[id] = nil
        P.defaults.set(allowed, forKey: "scriptsAllowed")
        sync()
    }

    /// Once more, after it gave up.
    func again(_ id: String) { failed[id] = nil; fell[id] = nil; resting.remove(id); sync() }

    /// Whether what it waits for is going on, if it runs and has said.
    func on(_ id: String) -> Bool? { running[id] == nil ? nil : status[id]?.said }

    // MARK: running

    /// Starts what should run and stops the rest. Call it when rules, scripts, approvals or the pause change.
    func sync() {
        guard live, !syncing else { return }             // what it saves itself comes straight back here
        syncing = true; defer { syncing = false }
        read()
        let wanted = P.livingLight ? Set(Rules.shared.parts.filter { $0.on && $0.when.kind == .script }.map(\.when.value)) : []
        let run = Dictionary(all.filter { wanted.contains($0.id) && allowed[$0.id] == $0.hash }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (id, r) in running where run[id]?.hash != r.hash { stop(id) }
        // One that gave up stays so until its text changes, somebody asks again or no rule wants it for a while.
        for (id, hash) in failed where run[id]?.hash != hash { failed[id] = nil; status[id] = nil }
        for id in Array(fell.keys) where run[id] == nil { fell[id] = nil; resting.remove(id) }
        for id in Array(status.keys) where run[id] == nil { status[id] = nil }
        for (id, s) in run where running[id] == nil && failed[id] == nil && !resting.contains(id) { start(s) }
        write()
        measure()
    }

    static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("glow-scripts-\(Bundle.main.bundleIdentifier ?? "glow")") }

    private static var environment: [String: String] {
        ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin", "HOME": NSHomeDirectory(), "USER": NSUserName(), "SHELL": "/bin/zsh",
         "LANG": "en_US.UTF-8", "TMPDIR": NSTemporaryDirectory()]
    }

    private func start(_ s: Script) {
        // What runs is a copy of the text that was allowed, written now. A new file each time: a shell reads as it goes.
        let file = Self.folder.appendingPathComponent(s.id)
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard (try? s.code.write(to: file, atomically: true, encoding: .utf8)) != nil else { return give(s.id, s.hash, t("Δεν γράφεται το αρχείο του.", "Its file can't be written.")) }
        let id = s.id, hash = s.hash
        let token = UUID()
        tokens[id] = token
        var now = status[id] ?? Status(); now.state = .running; now.said = nil; now.at = nil; now.error = nil; now.cpu = nil; now.heavy = nil
        status[id] = now
        guard let p = ScriptProcess(Script.interpreter(s.code) + [file.path], environment: Self.environment, folder: NSHomeDirectory(),
                                    flood: { [weak self] in if self?.tokens[id] == token { self?.flooded(id) } },
                                    line: { [weak self] text, isError in if self?.tokens[id] == token { self?.heard(id, text, isError: isError) } },
                                    exit: { [weak self] status in if self?.tokens[id] == token { self?.ended(id, status) } })
        else { return give(id, hash, t("Δεν ξεκινά.", "It doesn't start.")) }
        running[id] = Running(process: p, hash: hash)
        samples[id] = [(Date(), 0)]; flood[id] = nil
    }

    private var tokens: [String: UUID] = [:]                // what an earlier run of it still says doesn't count
    private var resting: Set<String> = [], syncing = false    // resting: fell a moment ago, and starts again shortly

    /// Ends it without a word to the rules, except that nothing goes on waiting for it.
    private func stop(_ id: String) {
        tokens[id] = nil
        running.removeValue(forKey: id)?.process?.stop()
        samples[id] = nil; flood[id] = nil
        Answers.shared.clear(id, hue: nil, kind: .script)
    }

    func stopAll() {
        for r in running.values { r.process?.end() }
        running = [:]; tokens = [:]; live = false
        try? FileManager.default.removeItem(at: Self.folder)
    }

    private func heard(_ id: String, _ text: String, isError: Bool) {
        guard var r = running[id], var now = status[id] else { return }
        var f = flood[id] ?? (Date(), 0)
        if Date().timeIntervalSince(f.since) > 10 { f = (Date(), 0) }
        f.lines += 1; flood[id] = f
        if f.lines > ScriptProcess.burst { return flooded(id) }
        let word = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !isError, word == "on" || word == "off" {
            let on = word == "on"
            guard on != r.on else { return }
            r.on = on; running[id] = r
            now.said = on; now.at = Date(); status[id] = now
            write()
            said(id, on)
        } else if !word.isEmpty {
            now.notes = Array((now.notes + [String(word.prefix(200))]).suffix(20))
            status[id] = now
            write(soon: true)
        }
    }

    private func flooded(_ id: String) {
        guard let r = running[id] else { return }
        give(id, r.hash, t("Έγραφε συνέχεια.", "It wouldn't stop writing."))
        stop(id)
    }

    private func ended(_ id: String, _ code: Int32) {
        guard let r = running.removeValue(forKey: id) else { return }
        tokens[id] = nil; samples[id] = nil; resting.insert(id)
        Answers.shared.clear(id, hue: nil, kind: .script)
        let recent = (fell[id] ?? []).filter { Date().timeIntervalSince($0) < window } + [Date()]
        fell[id] = recent
        if recent.count >= falls {
            resting.remove(id)
            let signal = code & 0x7f
            let how = signal != 0 ? t("σήμα \(signal)", "signal \(signal)") : t("κωδικός \((code >> 8) & 0xff)", "status \((code >> 8) & 0xff)")
            return give(id, r.hash, t("Έκλεισε \(falls) φορές σε ένα λεπτό (\(how)).", "It ended \(falls) times in a minute (\(how))."))
        }
        status[id]?.said = nil
        write()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { self.resting.remove(id); self.sync() } }
    }

    private func give(_ id: String, _ hash: String, _ why: String) {
        failed[id] = hash
        var now = status[id] ?? Status(); now.state = .failed; now.said = nil; now.error = why; now.cpu = nil; now.heavy = nil
        status[id] = now
        write()
    }

    // MARK: what it costs, and what the AI may read

    /// Looks at the processor time of what runs, every ten seconds.
    private func measure() {
        if running.isEmpty { meter?.invalidate(); meter = nil; return }
        guard meter == nil else { return }
        let t = Timer(timeInterval: 10, repeats: true) { _ in MainActor.assumeIsolated { Scripts.shared.sample() } }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        meter = t
    }

    func sample(at now: Date = Date()) {
        for (id, r) in running {
            guard let used = r.process?.used else { continue }
            var s = (samples[id] ?? []) + [(now, used)]
            while s.count > 2, now.timeIntervalSince(s[1].at) >= 55 { s.removeFirst() }
            samples[id] = s
            guard let first = s.first, now.timeIntervalSince(first.at) > 0.1 else { continue }
            let span = now.timeIntervalSince(first.at), percent = max(0, used - first.used) / span * 100
            status[id]?.cpu = (percent * 10).rounded() / 10
            status[id]?.heavy = span >= 55 && percent > 5
        }
        write(soon: true)
    }

    /// For an AI's tools, which are another process: how each one is doing.
    private func write(soon: Bool = false) {
        guard live else { return }
        if soon {
            guard !writing else { return }
            writing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { self.writing = false; self.write() } }
            return
        }
        let now = (try? JSONEncoder().encode(status)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        if now != P.defaults.string(forKey: "scriptStatus") { P.defaults.set(now, forKey: "scriptStatus") }
    }

    static var reported: [String: Status] {
        P.defaults.string(forKey: "scriptStatus").flatMap { try? JSONDecoder().decode([String: Status].self, from: Data($0.utf8)) } ?? [:]
    }
}
