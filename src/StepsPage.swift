// Where a rule is written as text: what is wrong with it shows as you type, and each of its states can be tried.
import AppKit
import SwiftUI

struct StepsEditor: View {
    let id: String, done: (Rule?) -> Void            // with the rule once it has been saved
    @State private var text: String
    @State private var read: (name: String, steps: Steps?, mistakes: [Mistake]) = ("", nil, [])
    @State private var problem: String?
    @State private var line: Int?                    // to go to
    @State private var help = false
    private let old: Steps?, fresh: Bool

    init(id: String, old: Rule?, text: String? = nil, done: @escaping (Rule?) -> Void) {
        self.id = id; self.old = old?.steps; fresh = old == nil; self.done = done
        _text = State(initialValue: text ?? old?.steps?.text ?? Steps.example)
    }

    var body: some View {
        Panel {
            CodeView(text: $text, bad: Set(read.mistakes.map(\.line)), line: $line)
                .frame(height: min(max(CGFloat(text.split(separator: "\n", omittingEmptySubsequences: false).count) * 17 + 24, 220), 420))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)).padding(.vertical, 12)
            if read.mistakes.isEmpty { if let steps = read.steps { states(steps) } } else { mistakes }
            PanelLine()
            DisclosureGroup(isExpanded: $help) {
                Text(Self.help).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
            } label: { Text(t("Τι μπορώ να γράψω", "What I can write")).font(.system(size: 12)).frame(height: 36).contentShape(Rectangle()).onTapGesture { help.toggle() } }
            PanelLine()
            HStack {
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange).lineLimit(2) }
                Spacer()
                Button(t("Άκυρο", "Cancel")) { done(nil) }.keyboardShortcut(.cancelAction)
                Button(fresh ? t("Επόμενο", "Next") : t("Αποθήκευση", "Save"), action: save).buttonStyle(.borderedProminent).tint(Skin.accent).disabled(read.steps == nil)
            }
            .controlSize(.small).frame(height: 46)
        }
        .task(id: text) {
            if read.steps != nil || !read.mistakes.isEmpty { do { try await Task.sleep(for: .milliseconds(250)) } catch { return } }      // while typing
            read = Steps.read(text, names: .here(old)); problem = nil
        }
    }

    private var mistakes: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(read.mistakes.prefix(5).enumerated()), id: \.offset) { _, m in
                Button { line = m.line } label: {
                    Label(m.says, systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain).help(t("Πήγαινε στη γραμμή", "Go to the line"))
            }
            if read.mistakes.count > 5 { Text(t("και άλλα \(read.mistakes.count - 5)", "and \(read.mistakes.count - 5) more")).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
    }

    /// What was understood, in words, with a way to see each.
    @ViewBuilder private func states(_ steps: Steps) -> some View {
        let trigger = Trigger(Rule(id: id, name: read.name, steps: steps))
        if let no = now(steps.only) { Label(t("Τώρα δεν θα έπαιζε: \(no)", "It wouldn't play now: \(no)"), systemImage: "clock").font(.system(size: 11)).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10) }
        ForEach(Array(steps.states.enumerated()), id: \.offset) { i, s in
            PanelLine()
            HStack(spacing: 10) {
                Text("\(i + 1)").font(.system(size: 11, weight: .semibold)).frame(width: 21, height: 21).background(Color.white.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.id).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text(s.when.map(\.text).joined(separator: t(" ή ", " or ")) + (s.again ? t(", ξανά μέχρι να απαντήσεις", ", again until you answer") : "")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    if let no = now(s.only) { Text(t("Τώρα δεν θα έπαιζε: \(no)", "It wouldn't play now: \(no)")).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(1) }
                }
                Spacer(minLength: 6)
                Button { trigger.play(trigger.states[i]) } label: { Image(systemName: "play.fill") }.help(t("Δοκίμασέ την στην οθόνη", "Try it on the screen")).accessibilityLabel(t("Δοκίμασε: \(s.id)", "Try \(s.id)"))
                if let bye = trigger.states[i].leaving {
                    Button { trigger.play(bye) } label: { Image(systemName: "arrow.up.right") }.help(t("Δοκίμασε την έξοδο", "Try its way out")).accessibilityLabel(t("Δοκίμασε την έξοδο: \(s.id)", "Try the way out of \(s.id)"))
                }
            }
            .controlSize(.small).padding(.vertical, 8)
        }
    }

    /// What is in the way just now. The app in front is always Glow while you read this, so that isn't asked.
    private func now(_ only: Steps.Only?) -> String? {
        var o = only; o?.front = nil; o?.notFront = nil
        return o?.against(.init(charger: onACPower()))
    }

    private func save() {
        do { done(try Rules.shared.set(text: text, id: id)) } catch { problem = (error as? Mistake)?.says ?? (error as? Problem)?.text ?? error.localizedDescription }
    }

    private static let help = t("""
    when       τι τη φέρνει· πολλά μαζί: [ { … }, { … } ]
      signal "build-ok"     app, window, front "Safari"     device "AirPods"
      shortcut "option+k"   time "18:00"   every 50   sound "AirPods" ή true
      camera, microphone, internet, wifi, vpn, lowpower, heat, capslock: true
      και μαζί:  "ends": true          όταν τελειώνει, όχι όταν αρχίζει
                 "for_minutes": 30     μόνο αφού κρατήσει τόσο
    out        true: βγαίνει όταν τελειώσει ό,τι την έφερε. Ή άλλη αφορμή: { … }
    repeat     true: ξανά κάθε 30 δευτερόλεπτα, μέχρι να καθαρίσει το σήμα
    only_if    για όλο το rule ή για μία κατάσταση
      time "09:00-18:00"   days "mon-fri" ή ["mon", "sat"]
      power "battery" ή "charger"   in_front, not_in_front "Xcode"
    """, """
    when       what brings it in; several: [ { … }, { … } ]
      signal "build-ok"     app, window, front "Safari"     device "AirPods"
      shortcut "option+k"   time "18:00"   every 50   sound "AirPods" or true
      camera, microphone, internet, wifi, vpn, lowpower, heat, capslock: true
      together with:  "ends": true          when it ends, not when it starts
                      "for_minutes": 30     only once it has lasted that long
    out        true: goes out when what brought it in ends. Or something else: { … }
    repeat     true: again every 30 seconds, until the signal is cleared
    only_if    for the whole rule or for one state
      time "09:00-18:00"   days "mon-fri" or ["mon", "sat"]
      power "battery" or "charger"   in_front, not_in_front "Xcode"
    """)
}

/// Plain text with straight quotes, and a mark on the lines that are wrong.
private struct CodeView: NSViewRepresentable {
    @Binding var text: String
    let bad: Set<Int>
    @Binding var line: Int?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView(), v = scroll.documentView as! NSTextView
        v.delegate = context.coordinator
        v.isRichText = false; v.allowsUndo = true; v.usesFindBar = true
        // macOS would turn "these" into curly ones, which JSON doesn't know.
        v.isAutomaticQuoteSubstitutionEnabled = false; v.isAutomaticDashSubstitutionEnabled = false; v.isAutomaticTextReplacementEnabled = false
        v.isAutomaticSpellingCorrectionEnabled = false; v.isContinuousSpellCheckingEnabled = false; v.isGrammarCheckingEnabled = false
        v.font = .monospacedSystemFont(ofSize: 12, weight: .regular); v.textColor = .white.withAlphaComponent(0.9)
        v.insertionPointColor = .white; v.backgroundColor = NSColor.black.withAlphaComponent(0.35); v.textContainerInset = CGSize(width: 8, height: 10)
        v.setAccessibilityLabel(t("Το κείμενο του κανόνα", "The rule's text"))
        v.string = text
        scroll.drawsBackground = false; scroll.hasHorizontalScroller = false; scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let v = scroll.documentView as? NSTextView, let layout = v.layoutManager else { return }
        if v.string != text { v.string = text }
        let whole = NSRange(location: 0, length: (v.string as NSString).length)
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)
        for n in bad { if let r = Self.range(of: n, in: v.string) { layout.addTemporaryAttribute(.backgroundColor, value: NSColor.systemOrange.withAlphaComponent(0.32), forCharacterRange: r) } }
        if let line {
            if let r = Self.range(of: line, in: v.string) { v.window?.makeFirstResponder(v); v.setSelectedRange(NSRange(location: NSMaxRange(r), length: 0)); v.scrollRangeToVisible(r) }
            DispatchQueue.main.async { self.line = nil }
        }
    }

    static func range(of line: Int, in s: String) -> NSRange? {
        var at = 0
        for (i, l) in s.components(separatedBy: "\n").enumerated() {
            let n = (l as NSString).length
            if i == line - 1 { return NSRange(location: at, length: n) }
            at += n + 1
        }
        return nil
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeView
        init(_ p: CodeView) { parent = p }
        func textDidChange(_ n: Notification) { if let v = n.object as? NSTextView { parent.text = v.string } }
    }
}
