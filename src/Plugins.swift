// Effects made by other people. Each is a folder with effect.json, which describes it, and effect.metal,
// one function that says what colour each point of the screen is. docs/making-effects.md is the guide.
//
// A plugin is only ever a fragment shader: it gets the time and the size of the screen and gives back a colour.
// It can't read files, reach the network or see what is on the screen. What it could do is be a nuisance,
// so Glow looks at it before accepting it, and keeps the last word on where it draws and when it ends.
import AppKit
import CryptoKit
import Metal

struct Problem: Error, Equatable {
    let text: String
    init(_ el: String, _ en: String) { text = t(el, en) }
}

// MARK: - effect.json

struct Manifest: Decodable, Equatable {
    enum Kind: String, Decodable { case edge, wake }
    enum Edge: String, Decodable, CaseIterable { case top, bottom, left, right }
    struct Control: Decodable, Equatable, Identifiable {
        let id: String, name: String
        let min: Double?, max: Double?, value: Double?       // a slider,
        let color: String?                                   // or a colour
        var start: [Double] { color.flatMap(Tone.init(hex:)).map { [$0.r, $0.g, $0.b] } ?? [value ?? min ?? 0] }
    }

    let format: Int, id: String, kind: Kind, duration: Double
    private(set) var name: String, author: String?, about: String?
    let color: String?
    let leaving: Double?                                     // how long it plays when something is pulled out
    let edges: [Edge]?, depth: Double?
    let poster: Double?
    let controls: [Control]?

    var tone: Tone { color.flatMap(Tone.init(hex:)) ?? Tone(0.55, 0.60, 1.0) }
    var reach: CGFloat { CGFloat(depth ?? 112) }
    var sides: [Edge] { edges ?? [.bottom] }

    static func read(_ data: Data) throws -> Manifest {
        var m: Manifest
        do { m = try JSONDecoder().decode(Manifest.self, from: data) }
        catch let e as DecodingError {
            func path(_ c: DecodingError.Context, _ last: CodingKey? = nil) -> String { (c.codingPath + (last.map { [$0] } ?? [])).map { $0.intValue.map { "\($0 + 1)" } ?? $0.stringValue }.joined(separator: " › ") }
            switch e {
            case .keyNotFound(let k, let c): throw Problem("effect.json: λείπει το «\(path(c, k))».", "effect.json: “\(path(c, k))” is missing.")
            case .typeMismatch(_, let c), .valueNotFound(_, let c): throw Problem("effect.json: το «\(path(c))» δεν έχει σωστή τιμή.", "effect.json: “\(path(c))” has the wrong kind of value.")
            case .dataCorrupted(let c) where !c.codingPath.isEmpty: throw Problem("effect.json: το «\(path(c))» δεν έχει σωστή τιμή.", "effect.json: “\(path(c))” has a value Glow doesn't know.")
            default: throw Problem("Το effect.json δεν είναι σωστό JSON.", "effect.json isn't valid JSON.")
            }
        }
        // Someone else may have written these, and they're shown to people and to AIs: one line each, and not a long one.
        func line(_ s: String, _ most: Int) -> String { String(s.components(separatedBy: .controlCharacters.union(.newlines)).joined(separator: " ").prefix(most)) }
        m.name = line(m.name, 41); m.author = m.author.map { line($0, 80) }; m.about = m.about.map { line($0, 300) }
        func need(_ ok: Bool, _ el: String, _ en: String) throws { if !ok { throw Problem("effect.json: " + el, "effect.json: " + en) } }
        try need(m.format == 1, "αυτό το εφέ θέλει νεότερο Glow.", "this effect needs a newer Glow.")
        try need(m.id.range(of: "^[a-z0-9][a-z0-9-]*(\\.[a-z0-9-]+)*$", options: .regularExpression) != nil && (3...60).contains(m.id.count),
                 "το «id» θέλει μικρά λατινικά, αριθμούς, τελείες και παύλες.", "“id” takes lowercase letters, digits, dots and dashes.")
        try need((1...40).contains(m.name.count), "το «name» θέλει 1 έως 40 χαρακτήρες.", "“name” takes 1 to 40 characters.")
        let longest = m.kind == .wake ? 3.0 : 5.0
        try need((0.4...longest).contains(m.duration), "το «duration» είναι από 0.4 έως \(longest) δευτερόλεπτα.", "“duration” goes from 0.4 to \(longest) seconds.")
        if let l = m.leaving { try need((0.3...3).contains(l) && m.kind == .edge, "το «leaving» είναι από 0.3 έως 3 δευτερόλεπτα, μόνο για «edge».", "“leaving” goes from 0.3 to 3 seconds, for “edge” only.") }
        try need((40...240).contains(m.reach), "το «depth» είναι από 40 έως 240.", "“depth” goes from 40 to 240.")
        try need(!m.sides.isEmpty, "το «edges» είναι άδειο.", "“edges” is empty.")
        if let p = m.poster { try need(p >= 0 && p < m.duration, "το «poster» πρέπει να είναι πριν το τέλος.", "“poster” has to come before the end.") }
        if let c = m.color { try need(Tone(hex: c) != nil, "το «color» γράφεται σαν #FF8800.", "“color” is written like #FF8800.") }
        let all = m.controls ?? []
        try need(all.count <= 8, "έως 8 «controls».", "no more than 8 “controls”.")
        try need(Set(all.map(\.id)).count == all.count, "δύο «controls» έχουν το ίδιο «id».", "two “controls” share an “id”.")
        for c in all {
            try need(c.id.range(of: "^[a-zA-Z][a-zA-Z0-9]{0,30}$", options: .regularExpression) != nil && !reserved.contains(c.id),
                     "το control «\(c.id)» θέλει άλλο «id».", "the control “\(c.id)” needs another “id”.")
            if let colour = c.color { try need(Tone(hex: colour) != nil, "το χρώμα του «\(c.id)» γράφεται σαν #FF8800.", "the colour of “\(c.id)” is written like #FF8800.") }
            else if let lo = c.min, let hi = c.max { try need(lo < hi && abs(lo) < 1e6 && abs(hi) < 1e6 && (lo...hi).contains(c.value ?? lo), "στο «\(c.id)» το «value» πρέπει να είναι ανάμεσα σε «min» και «max».", "in “\(c.id)”, “value” has to be between “min” and “max”.") }
            else { try need(false, "το «\(c.id)» θέλει «color», ή «min» και «max».", "“\(c.id)” needs a “color”, or a “min” and a “max”.") }
        }
        return m
    }

    /// Words Metal keeps for itself, of those someone might pick.
    private static let reserved: Set<String> = ["float", "float2", "float3", "float4", "half", "int", "uint", "bool", "char", "short", "long", "double", "void", "constant", "device", "thread",
        "threadgroup", "vertex", "fragment", "kernel", "struct", "class", "enum", "union", "for", "while", "do", "if", "else", "switch", "case", "default", "break", "continue", "return",
        "true", "false", "const", "static", "inline", "template", "typename", "using", "namespace", "operator", "new", "delete", "this", "auto", "sampler", "texture", "metal", "signed", "unsigned", "public", "private", "goto", "typedef", "sizeof"]
}

// MARK: - A plugin that has compiled

struct Plugin: Equatable, Identifiable, @unchecked Sendable {
    let manifest: Manifest, folder: URL
    let mark: String                                         // changes with any change in its files
    var level: Float = 1                                     // evens it out with the others
    let pipelines: [MTLPixelFormat: MTLRenderPipelineState]

    var id: String { manifest.id }
    var key: String { "plugin:" + manifest.id }
    var poster: Double { manifest.poster ?? manifest.duration * 0.45 }
    static func == (a: Plugin, b: Plugin) -> Bool { a.id == b.id && a.mark == b.mark && a.level == b.level }

    func duration(out: Bool) -> Double { out ? manifest.leaving ?? manifest.duration : manifest.duration }

    /// The controls as the shader takes them, one float after another.
    func values(_ look: Look) -> [Float] {
        let set = look.controls[id] ?? [:]
        var all: [Float] = []
        for c in manifest.controls ?? [] {
            var v = set[c.id] ?? c.start
            if v.count != c.start.count || !v.allSatisfy(\.isFinite) { v = c.start }
            all += v.map { Float(c.color != nil ? $0.kept(in: 0...1) : $0.kept(in: c.min!...c.max!)) }
        }
        return all.isEmpty ? [0] : all
    }

    func strips(_ size: CGSize) -> [CGRect] {
        if manifest.kind == .wake { return [CGRect(origin: .zero, size: size)] }
        let d = manifest.reach, on = Set(manifest.sides), w = size.width, h = size.height
        let above = on.contains(.top) ? d : 0, below = on.contains(.bottom) ? d : 0
        var all: [CGRect] = []
        if above > 0 { all.append(CGRect(x: 0, y: 0, width: w, height: d)) }
        if below > 0 { all.append(CGRect(x: 0, y: h - d, width: w, height: d)) }
        if on.contains(.left) { all.append(CGRect(x: 0, y: above, width: d, height: h - above - below)) }
        if on.contains(.right) { all.append(CGRect(x: w - d, y: above, width: d, height: h - above - below)) }
        return all
    }

    // MARK: compiling

    static let files = ["effect.json", "effect.metal"]

    static func read(_ folder: URL) throws -> (json: Data, metal: String, mark: String) {
        func file(_ name: String, _ most: Int) throws -> Data {
            let url = folder.appendingPathComponent(name)
            guard let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true else { throw Problem("Λείπει το \(name).", "\(name) is missing.") }
            guard (v.fileSize ?? 0) <= most, let d = try? Data(contentsOf: url), d.count <= most else { throw Problem("Το \(name) είναι πολύ μεγάλο.", "\(name) is too big.") }
            return d
        }
        let json = try file(files[0], 64_000), code = try file(files[1], 256_000)
        guard let metal = String(data: code, encoding: .utf8) else { throw Problem("Το effect.metal δεν είναι κείμενο UTF-8.", "effect.metal isn't UTF-8 text.") }
        return (json, metal, SHA256.hash(data: json + [0] + code).prefix(12).map { String(format: "%02x", $0) }.joined())
    }

    static func load(_ folder: URL) throws -> Plugin {
        let (json, metal, mark) = try read(folder)
        return try make(Manifest.read(json), metal, mark: mark, folder: folder)
    }

    static func make(_ m: Manifest, _ metal: String, mark: String, folder: URL) throws -> Plugin {
        guard let device = LightRenderer.gpu else { throw Problem("Αυτό το Mac δεν έχει Metal.", "This Mac has no Metal.") }
        // Nothing but its own text: an include could pull in any file on the Mac.
        let code = try Self.plain(metal)
        let barred = #"#(?!\s*(define|undef|if|ifdef|ifndef|else|elif|endif)\b)|##|%:|<:|\?\?|//|/\*|@|__has_|_Pragma|\[\s*\[|\b(__)?asm|__attribute|\b(device|threadgroup|import)\b"#
        guard code.range(of: barred, options: .regularExpression) == nil else {
            throw Problem("effect.metal: από τις εντολές με # επιτρέπονται μόνο #define και #if, και όχι [[attributes]] ή device.", "effect.metal: of the lines with #, only #define and #if are allowed, and no [[attributes]] or device.")
        }
        let options = MTLCompileOptions()
        options.fastMathEnabled = false                      // so that the check for broken numbers isn't optimised away
        let library: MTLLibrary
        do { library = try device.makeLibrary(source: wrap(m, code), options: options) }
        catch { throw complaint(error) }
        var made: [MTLPixelFormat: MTLRenderPipelineState] = [:]
        for format in [LightRenderer.format, .bgra8Unorm] {
            do { made[format] = try LightRenderer.pipeline(device, library, "pluginFragment", format) } catch { throw complaint(error) }
        }
        return Plugin(manifest: m, folder: folder, mark: mark, pipelines: made)
    }

    /// The code without its comments, and only if what is left can be read in one way. This is what gets compiled, and not the file
    /// itself: whatever the compiler would have made of a comment, it never sees it. Every line keeps its number.
    static func plain(_ metal: String) throws -> String {
        // One kind of line end, scalar by scalar: to Swift a return with an accent on it is a single letter.
        var text = String.UnicodeScalarView(), last: Unicode.Scalar = " "
        for c in metal.unicodeScalars {
            if c == "\r" { text.append("\n") } else if !(c == "\n" && last == "\r") && !(c == "\u{FEFF}" && text.isEmpty) { text.append(c) }
            last = c
        }
        // A line that ends with \ goes on in the next one. The line ends taken away come back at the next one that stays.
        var joined = "", owed = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let end = line.reversed().drop { $0 == " " || $0 == "\t" }
            if end.first == "\\" { joined.unicodeScalars.append(contentsOf: end.dropFirst().reversed()); owed += 1; continue }
            joined.unicodeScalars.append(contentsOf: line)
            joined += String(repeating: "\n", count: owed + 1); owed = 0
        }
        owed = 0
        // Comments out, also one that is never closed. Strings stay, so that what looks like a comment in one isn't taken for it.
        let whole = joined as NSString
        var code = "", at = 0
        func take(_ s: String) {
            guard owed > 0, let end = s.range(of: "\n", options: .literal) else { code += s; return }
            code += s[..<end.lowerBound] + String(repeating: "\n", count: owed) + s[end.lowerBound...]; owed = 0
        }
        for m in parts.matches(in: joined, range: NSRange(location: 0, length: whole.length)) {
            take(whole.substring(with: NSRange(location: at, length: m.range.location - at)))
            let part = whole.substring(with: m.range)
            if part.hasPrefix("/") { code += " "; owed += part.unicodeScalars.filter { $0 == "\n" }.count } else { code += part }
            at = NSMaxRange(m.range)
        }
        take(whole.substring(from: at))
        // A quote that touches a word may be a raw string or part of a number, and one without its other half could be anything.
        let bare = code.replacingOccurrences(of: #"([A-Za-z0-9_]["'])|"[ !#-&(-.0-\[\]-~]*"|'[ !#-&(-.0-\[\]-~]*'"#, with: "$1 ", options: .regularExpression)
        guard !bare.unicodeScalars.contains(where: { "\"'\\$".unicodeScalars.contains($0) || !($0 == "\n" || $0 == "\t" || (" "..."~").contains($0)) }) else {
            throw Problem("effect.metal: έξω από τα σχόλια επιτρέπονται μόνο απλοί λατινικοί χαρακτήρες, χωρίς raw strings και χωρίς ' μέσα σε αριθμούς.", "effect.metal: outside comments, only plain ASCII is allowed, with no raw strings and no ' inside numbers.")
        }
        return code
    }
    private static let parts = try! NSRegularExpression(pattern: #"//[^\n]*|/\*[\s\S]*?(?:\*/|\z)|"(?:\\[^\n]|[^"\\\n])*"?|'(?:\\[^\n]|[^'\\\n])*'?"#)

    private static func complaint(_ error: Error) -> Problem {
        let s = error.localizedDescription
        if let r = s.range(of: #"effect\.metal:\d+:\d+: (fatal )?error: [^\n]*"#, options: .regularExpression) {
            let part = s[r].split(separator: ":", maxSplits: 4).map { $0.trimmingCharacters(in: .whitespaces) }
            if part.count == 5 { return Problem("effect.metal, γραμμή \(part[1]): \(part[4])", "effect.metal, line \(part[1]): \(part[4])") }
        }
        if s.contains("effect") && (s.lowercased().contains("undefined") || s.contains("symbol")) {
            return Problem("Το effect.metal δεν έχει τη συνάρτηση float4 effect(float2 p, Glow glow, Controls my).", "effect.metal has no function float4 effect(float2 p, Glow glow, Controls my).")
        }
        // Only what is said about Glow's own text. Anything else could quote another file.
        let why = s.range(of: #"(?m)^program_source:\d+:\d+: (fatal )?error: [^\n]*"#, options: .regularExpression).map { ": " + s[$0].prefix(200) } ?? "."
        return Problem("Το effect.metal δεν μεταφράζεται\(why)", "effect.metal doesn't compile\(why)")
    }

    /// Glow's own part goes first, so that nothing in the plugin can change what it means.
    static func wrap(_ m: Manifest, _ metal: String) -> String {
        var fields = "", fill = "", at = 0
        for c in m.controls ?? [] {
            if c.color != nil { fields += "float3 \(c.id); "; fill += "my.\(c.id)=float3(v[\(at)],v[\(at + 1)],v[\(at + 2)]); "; at += 3 }
            else { fields += "float \(c.id); "; fill += "my.\(c.id)=v[\(at)]; "; at += 1 }
        }
        if fields.isEmpty { fields = "float nothing;"; fill = "my.nothing=0.0;" }
        let wake = m.kind == .wake, d = Double(m.reach), on = Set(m.sides)
        let near = [on.contains(.top) ? "p.y" : nil, on.contains(.bottom) ? "u.H-p.y" : nil, on.contains(.left) ? "p.x" : nil, on.contains(.right) ? "u.W-p.x" : nil]
            .compactMap { $0 }.reduce("1e5") { "min(\($0),\($1))" }
        return LightRenderer.head + kit + """

        struct Controls { \(fields) };
        float4 effect(float2 p, Glow glow, Controls my);
        fragment float4 pluginFragment(V in [[stage_in]], constant U& u [[buffer(0)]], constant float* v [[buffer(1)]]) {
          float2 p=in.p.xy/u.scale+float2(u.ox,u.oy);
          Glow g; g.size=float2(u.W,u.H); g.notch=float2(u.pillX,u.pillY+u.pillH*0.5); g.notchSize=float2(u.pillW,u.pillH);
          g.time=u.t; g.duration=u.length; g.progress=saturate(u.t/u.length); g.side=u.from; g.leaving=u.leaving>0.5; g.hasNotch=u.notch>0.5;
          Controls my; \(fill)
          float4 c=effect(p,g,my);
          if(!all(isfinite(c))) c=float4(0.0);
          float3 L=max(c.rgb,0.0); float end=1.0-smoothstep(u.length-0.25,u.length-0.03,u.t), dark=0.0;
          \(wake ? "float start=smoothstep(0.0,0.08,u.t); dark=mix(1.0,saturate(c.a),start)*end; L*=start;"
                 : "float near=\(near); L*=smoothstep(\(d),\(d * 0.6),near);")
          L=min(dye(L,p,u)*end*u.gain*u.level,u.peak);
          float m=max(L.r,max(L.g,L.b));
          return float4(L,max(dark,saturate(m*0.8))); }
        #line 1 "effect.metal"

        """ + metal
    }

    /// What every plugin gets for free.
    private static let kit = """

    struct Glow {
      float2 size;        // the screen, in points; (0,0) is its top left corner
      float2 notch;       // the middle of the notch
      float2 notchSize;
      float time;         // seconds since it began
      float duration;
      float progress;     // the same, from 0 to 1
      float side;         // where the cable is: 0 left, 1 right, 2 not known
      bool leaving;       // something was pulled out, not plugged in
      bool hasNotch;      // whether the screen really has one
    };
    namespace kit {
      static float random(float n){ return fract(sin(n)*43758.5453); }
      static float random(float2 p){ return fract(sin(dot(p,float2(12.9898,78.233)))*43758.5453); }
      static float noise(float x){ float i=floor(x), f=fract(x); f=f*f*(3.0-2.0*f); return mix(random(i),random(i+1.0),f); }
      static float noise(float2 p){ float2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
        return mix(mix(random(i),random(i+float2(1,0)),f.x),mix(random(i+float2(0,1)),random(i+float2(1,1)),f.x),f.y); }
      // Signed distance to a rounded box of half size b round the middle.
      static float box(float2 p, float2 b, float r){ float2 q=abs(p)-b+r; return length(max(q,0.0))+min(max(q.x,q.y),0.0)-r; }
      // How far along the screen from the cable, 0 to 1. From the middle outwards when the side isn't known.
      static float along(float2 p, Glow g){ return g.side>1.5?abs(p.x/g.size.x-0.5)*2.0:g.side>0.5?1.0-p.x/g.size.x:p.x/g.size.x; }
      // A soft line of light, d points away.
      static float line(float d, float width){ return exp(-abs(d)/width); }
      // In over the first seconds, out over the last.
      static float fade(Glow g, float in_, float out_){ return smoothstep(0.0,in_,g.time)*(1.0-smoothstep(g.duration-out_,g.duration,g.time)); }
    }
    """
}

// MARK: - Looking a plugin over

/// Draws a plugin where nobody sees it and measures it.
enum Inspector {
    static var hung: Problem { Problem("Κόλλησε την κάρτα γραφικών. Μήπως έχει βρόχο που δεν τελειώνει;", "It hung the graphics card. Is there a loop that never ends?") }
    static let slowest = 12.0                                // milliseconds a frame; a display wants a new one every 8 to 16

    /// How many times a check waits a quarter of a second for other programs to leave the card some room.
    static let patience = 24
    static var busy: Problem { Problem("Η κάρτα γραφικών έχει πολλή δουλειά αυτή τη στιγμή, οπότε το εφέ δεν μπορεί να ελεγχθεί. Δοκίμασε ξανά σε λίγο.", "The graphics card is busy right now, so the effect can't be checked. Try again in a while.") }
    /// Whether a flat colour took a good part of what an effect may, more often than not.
    static func crowded(_ flat: [Double], _ most: Double) -> Bool { flat.sorted()[flat.count / 2] > most / 5 }
    /// The least an effect can do.
    private static let flat: MTLRenderPipelineState? = LightRenderer.gpu.flatMap { d in
        guard let l = try? d.makeLibrary(source: LightRenderer.head + "\nfragment float4 flatFragment(V in [[stage_in]]) { return float4(0.1); }", options: nil) else { return nil }
        return try? LightRenderer.pipeline(d, l, "flatFragment", .bgra8Unorm)
    }

    /// Its level, if it's fit to be shown.
    static func check(_ p: Plugin) throws -> Float {
        guard let device = LightRenderer.gpu, let queue = device.makeCommandQueue(), let pipe = p.pipelines[.bgra8Unorm] else { throw Problem("Αυτό το Mac δεν έχει Metal.", "This Mac has no Metal.") }
        let mac = CGSize(width: 1512, height: 982), display = CGSize(width: 1920, height: 1080), wake = p.manifest.kind == .wake
        var kept: [String: MTLTexture] = [:]
        func texture(_ w: Int, _ h: Int) throws -> MTLTexture {
            if let t = kept["\(w)x\(h)"] { return t }
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: max(w, 1), height: max(h, 1), mipmapped: false)
            d.usage = .renderTarget; d.storageMode = .shared
            guard let made = device.makeTexture(descriptor: d) else { throw Problem("Δεν φτάνει η μνήμη.", "Not enough memory.") }
            kept["\(w)x\(h)"] = made
            return made
        }
        struct Moment { var time: Double, out = false, values: [Float], side: Float = 0, notch = true, size: CGSize }
        /// Draws parts of the screen and says how many milliseconds the GPU took.
        func draw(_ m: Moment, _ parts: [CGRect], _ scale: Double, with other: MTLRenderPipelineState? = nil) throws -> Double {
            guard let b = queue.makeCommandBuffer() else { throw Problem("Η κάρτα γραφικών δεν απαντά.", "The graphics card doesn't answer.") }
            for part in parts {
                var u = LightUniforms()
                u.gain = 1; u.scale = Float(scale); u.W = Float(m.size.width); u.H = Float(m.size.height)
                u.ox = Float(part.minX); u.oy = Float(part.minY); u.side = m.side; u.from = m.side
                u.pillX = u.W / 2; u.pillW = 185; u.pillH = 32; u.pillR = 10
                if !m.notch { u.notch = 0; u.pillW = 0; u.pillH = 0 }
                LightScore.apply(.custom(p, out: m.out), at: m.time, to: &u)
                LightRenderer.encode(u, other ?? pipe, m.values, into: try texture(Int((part.width * scale).rounded()), Int(part.height * scale)), b)
            }
            let done = DispatchSemaphore(value: 0)
            b.addCompletedHandler { _ in done.signal() }
            b.commit()
            guard done.wait(timeout: .now() + 6) == .success, b.status == .completed else {
                throw hung
            }
            return (b.gpuEndTime - b.gpuStartTime) * 1000
        }
        var waits = 0
        /// A handful of pixels first, then more, so that something endless or very heavy is caught while it is still small.
        func weigh(_ m: Moment, _ parts: [CGRect], _ scale: Double) throws {
            for (share, most) in [(0.02, slowest / 2), (0.1, slowest / 2), (1.0, slowest)] {
                var ms = Double.infinity                     // the best of a few: an idle card starts slowly
                for _ in 0..<5 where ms > most { ms = min(ms, try draw(m, parts, scale * share)) }
                // While a film is being exported, say, everything looks heavy: a flat colour over the same pixels too.
                while ms > most, let flat, try crowded((0..<5).map { _ in try draw(m, parts, scale * share, with: flat) }, most) {
                    guard waits < patience else { throw busy }
                    waits += 1
                    Thread.sleep(forTimeInterval: 0.25)
                    ms = min(ms, try draw(m, parts, scale * share))
                }
                guard ms <= most else {
                    throw share < 1 ? Problem("Είναι πολύ βαρύ για την κάρτα γραφικών.", "It's far too heavy for the graphics card.")
                        : Problem("Είναι πολύ βαρύ: \(Int(ms)) ms το καρέ, με όριο \(Int(slowest)).", "It's too heavy: \(Int(ms)) ms a frame, and the limit is \(Int(slowest)).")
                }
            }
        }

        let controls = p.manifest.controls ?? [], plain = p.values(Look())
        // As set, and with every control at either end.
        func all(_ colour: Float, _ slider: (Manifest.Control) -> Double) -> [Float] { controls.flatMap { c -> [Float] in c.color != nil ? [colour, colour, colour] : [Float(slider(c))] } }
        let ends: [[Float]] = controls.isEmpty ? [plain] : [plain, all(0) { $0.min! }, all(1) { $0.max! }]
        let ways = p.manifest.leaving == nil ? [false] : [false, true]

        // How heavy: the same parts of the screen, at the same sharpness, as when it plays; and whole and small, as in the settings.
        let scale = wake ? 1.0 : 2.0, small = CGSize(width: 640, height: 380)
        for out in ways {
            for part in [0.03, 0.2, 0.4, 0.6, 0.8, 0.95] {
                let time = p.duration(out: out) * part
                for values in ends { try weigh(Moment(time: time, out: out, values: values, size: mac), p.strips(mac), scale) }
                for side in [Float(1), 2] { try weigh(Moment(time: time, out: out, values: plain, side: side, size: mac), p.strips(mac), scale) }
                try weigh(Moment(time: time, out: out, values: plain, side: 2, notch: false, size: display), p.strips(display), scale)
                try weigh(Moment(time: time, out: out, values: plain, size: small), [CGRect(origin: .zero, size: small)], 0.8)
            }
        }

        // What it looks like, all the way through.
        // At the other places a cable can be and on another display it's the same light, unless the effect asks where it is.
        let w = 192, tiles = 8, whole = CGRect(origin: .zero, size: mac)
        let takes: [(values: [Float], size: CGSize, side: Float)] = ends.map { ($0, mac, 0) } + [(plain, mac, 1), (plain, mac, 2), (plain, display, 2)]
        var level: Float = 1
        for out in ways {
            for (n, take) in takes.enumerated() {
                let values = take.values, sharp = Double(w) / take.size.width, h = Int((take.size.height * sharp).rounded(.down))
                let seen = try texture(w, h)
                var px = [UInt8](repeating: 0, count: w * h * 4)
                // The light of each tile over time, colour by colour, and for waking up how much it hides.
                let tracks = wake ? 4 : 3
                var film = [[Double]](repeating: [], count: tiles * tiles * tracks), fullest = 0.0, brightest = 0
                for time in stride(from: 0, to: p.duration(out: out), by: 1.0 / 60) {
                    _ = try draw(Moment(time: time, out: out, values: values, side: take.side, notch: take.size == mac, size: take.size), [CGRect(origin: .zero, size: take.size)], sharp)
                    seen.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, seen.width, seen.height), mipmapLevel: 0)
                    var sums = [Int](repeating: 0, count: tiles * tiles * 4), total = 0
                    px.withUnsafeBufferPointer { b in
                        for y in 0..<h {
                            for x in 0..<w {
                                let i = (y * w + x) * 4, tile = ((y * tiles / h) * tiles + x * tiles / w) * 4
                                for c in 0..<4 { sums[tile + c] += Int(b[i + c]) }
                                let m = Int(max(b[i], b[i + 1], b[i + 2])); total += m; brightest = max(brightest, m)
                            }
                        }
                    }
                    fullest = max(fullest, Double(total) / Double(w * h))
                    for tile in 0..<tiles * tiles { for c in 0..<tracks { film[tile * tracks + c].append(Double(sums[tile * 4 + c])) } }
                }
                if n == 0 {
                    guard brightest > 40, fullest > 0.02 else {
                        throw out ? Problem("Δεν φαίνεται τίποτα στην αποσύνδεση.", "Nothing shows when something is pulled out.") : Problem("Δεν φαίνεται τίποτα.", "Nothing shows.")
                    }
                    if !out {
                        // How strong it is, measured sharply enough for thin lines.
                        let W = 756, H = 491, sharper = try texture(W, H)
                        var all = [UInt8](repeating: 0, count: W * H * 4), most = 0.0
                        for time in stride(from: 0, to: p.manifest.duration, by: 0.05) {
                            _ = try draw(Moment(time: time, values: values, size: mac), [whole], 0.5)
                            sharper.getBytes(&all, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
                            var total = 0
                            all.withUnsafeBufferPointer { b in for i in stride(from: 0, to: b.count, by: 4) { total += Int(max(b[i], b[i + 1], b[i + 2])) } }
                            most = max(most, Double(total) / Double(W * H))
                        }
                        level = Float(wake ? min(1, 34 / max(most, 0.02)) : (4.4 / max(most, 0.02)).kept(in: 0.35...2.5))
                    }
                }
                // People can play it up to `fastest` times as fast. A few tiles are too small a part of the screen to matter.
                for c in 0..<tracks {
                    let of = (0..<tiles * tiles).map { film[$0 * tracks + c] }, top = of.compactMap { $0.max() }.max() ?? 0
                    guard top > 0 else { continue }
                    let many = of.filter { flashes($0, top: top, rate: Int(60 * fastest)) > 3 }.count
                    guard many < 4 else {
                        throw n == 0 || n >= ends.count ? Problem("Αναβοσβήνει πάνω από 3 φορές το δευτερόλεπτο.", "It flashes more than 3 times a second.")
                            : Problem("Με τις ρυθμίσεις του στην άκρη, αναβοσβήνει πάνω από 3 φορές το δευτερόλεπτο.", "With its controls at one end, it flashes more than 3 times a second.")
                    }
                }
            }
        }
        return level
    }

    /// Plugins never play faster than this, whatever the settings say.
    static let fastest = 1.5

    /// The most times the light goes down and up again within one second. A change under a third of `top` doesn't count.
    static func flashes(_ light: [Double], top: Double, rate: Int) -> Int {
        guard !light.isEmpty, top > 0 else { return 0 }
        var falls: [Int] = [], turn = light[0], falling = false
        for (i, v) in light.enumerated() {
            if falling { if v < turn { turn = v } else if v - turn > top / 3 { falling = false; turn = v } }
            else { if v > turn { turn = v } else if turn - v > top / 3 { falling = true; turn = v; falls.append(i) } }
        }
        return falls.map { from in falls.filter { $0 >= from && $0 < from + rate }.count }.max() ?? 0
    }
}

// MARK: - The ones installed

@MainActor final class Plugins: ObservableObject {
    static let shared = Plugins()
    struct Broken: Identifiable { let folder: URL, reason: String; var id: String { folder.path } }

    @Published private(set) var all: [Plugin] = []
    @Published private(set) var broken: [Broken] = []
    private var turn = 0, loading = false, held: [@MainActor () -> Void] = [], watcher: FolderWatcher?, strikes: [String: Int] = [:]

    #if TOOLS
    nonisolated static let folder = ProcessInfo.processInfo.environment["GLOW_EFFECTS"].map { URL(fileURLWithPath: $0) } ?? home
    /// For pictures: at once, and leaving no trace in the settings.
    func loadNow() { (all, broken, _) = Self.scan(Self.folder, known: [:], ready: []) }
    #else
    nonisolated static let folder = home
    #endif
    nonisolated private static let home = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Glow/Effects", isDirectory: true)
    nonisolated static let ending = "gloweffect"

    func plugin(_ key: String) -> Plugin? { all.first { $0.key == key } }
    var wakes: [Plugin] { all.filter { $0.manifest.kind == .wake } }
    var edges: [Plugin] { all.filter { $0.manifest.kind == .edge } }

    /// Runs it now, or once the folder has been read if that is going on. An effect an AI has just saved takes about a second
    /// to be checked, and until then its card would play something else.
    func whenRead(_ then: @escaping @MainActor () -> Void) { if loading { held.append(then) } else { then() } }

    /// Reads the folder again, away from the main thread.
    func load() {
        turn += 1; loading = true
        let mine = turn, ready = all, known = P.defaults.dictionary(forKey: "effectsChecked") as? [String: String] ?? [:]
        DispatchQueue.global(qos: .utility).async {
            let (good, bad, checked) = Self.scan(Self.folder, known: known, ready: ready)
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard mine == self.turn else { return }
                self.all = good; self.broken = bad
                if checked != known { P.defaults.set(checked, forKey: "effectsChecked") }
                self.loading = false
                let now = self.held; self.held = []
                for f in now { f() }
            } }
        }
    }

    nonisolated private static func scan(_ folder: URL, known: [String: String], ready: [Plugin]) -> ([Plugin], [Broken], [String: String]) {
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        var good: [Plugin] = [], bad: [Broken] = [], checked: [String: String] = [:]
        for f in found.filter({ $0.pathExtension == ending }).sorted(by: { $0.path < $1.path }) {
            do {
                let (json, metal, mark) = try Plugin.read(f)
                // Compiling is the slow part, so what hasn't changed isn't compiled again.
                var p = try ready.first { $0.mark == mark && $0.folder.path == f.path } ?? Plugin.make(Manifest.read(json), metal, mark: mark, folder: f)
                guard !good.contains(where: { $0.id == p.id }) else { throw Problem("Υπάρχει ήδη εφέ με id «\(p.id)».", "There is already an effect with the id “\(p.id)”.") }
                // Looked over once, and again only when its files change.
                if let old = known[p.mark] {
                    checked[p.mark] = old
                    guard let level = Float(old) else { throw Problem("Σταμάτησε γιατί καθυστερούσε την κάρτα γραφικών.", "It was stopped because it held up the graphics card.") }
                    p.level = level
                } else { p.level = try Inspector.check(p); checked[p.mark] = "\(p.level)" }
                good.append(p)
            } catch {
                bad.append(Broken(folder: f, reason: (error as? Problem)?.text ?? error.localizedDescription))
            }
        }
        return (good.sorted { $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending }, bad, checked)
    }

    /// It held up the graphics card while playing. Something else may have been to blame, so it takes more than one time.
    func heldUp(_ p: Plugin, badly: Bool = false) {
        strikes[p.mark, default: 0] += badly ? 3 : 1
        guard strikes[p.mark]! >= 3 else { return }
        var checked = P.defaults.dictionary(forKey: "effectsChecked") as? [String: String] ?? [:]
        checked[p.mark] = "slow"
        P.defaults.set(checked, forKey: "effectsChecked")
        all.removeAll { $0.id == p.id }                       // now, not when the folder has been read
        load()
    }

    /// Forgets what was decided about a folder and looks at it again.
    func retry(_ folder: URL) {
        if let mark = try? Plugin.read(folder).mark { forgive(mark) }
        load()
    }

    private func forgive(_ mark: String) {
        strikes[mark] = nil
        var checked = P.defaults.dictionary(forKey: "effectsChecked") as? [String: String] ?? [:]
        checked[mark] = nil
        P.defaults.set(checked, forKey: "effectsChecked")
    }

    /// Tests put their own in place of the Bin.
    nonisolated(unsafe) static var discard: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    /// The folder that has this id already, working or not.
    nonisolated static func home(of id: String) -> URL? {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
            .filter { $0.pathExtension == ending }.sorted { $0.path < $1.path }.first { (try? Manifest.read(Plugin.read($0).json))?.id == id }
    }

    /// Puts the two files of an effect that has been checked where they belong.
    @discardableResult
    nonisolated static func install(_ json: Data, _ metal: String, id: String) throws -> URL {
        let fm = FileManager.default, home = home(of: id) ?? folder.appendingPathComponent("\(id).\(ending)", isDirectory: true)
        do {
            let fresh = folder.appendingPathComponent(".new-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: fresh, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: fresh) }
            try json.write(to: fresh.appendingPathComponent(Plugin.files[0])); try Data(metal.utf8).write(to: fresh.appendingPathComponent(Plugin.files[1]))
            // The one it replaces may be someone's own work: to the Bin, never gone for good.
            if fm.fileExists(atPath: home.path) { try discard(home) }
            try fm.moveItem(at: fresh, to: home)
        } catch { throw Problem("Δεν αποθηκεύτηκε: \(error.localizedDescription)", "It couldn't be saved: \(error.localizedDescription)") }
        return home
    }

    /// Looks a folder over and, if it's fit, copies its two files in. Nothing else in the folder comes along.
    func add(_ source: URL, _ then: @escaping @MainActor (Result<Plugin, Problem>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result: Result<Plugin, Problem>
            do {
                let (json, metal, mark) = try Plugin.read(source)
                var p = try Plugin.make(Manifest.read(json), metal, mark: mark, folder: source)
                p.level = try Inspector.check(p)
                if Self.home(of: p.id)?.standardizedFileURL.path != source.standardizedFileURL.path { try Self.install(json, metal, id: p.id) }
                result = .success(p)
            } catch { result = .failure(error as? Problem ?? Problem(error.localizedDescription, error.localizedDescription)) }
            DispatchQueue.main.async { MainActor.assumeIsolated {
                if case .success(let p) = result {
                    self.forgive(p.mark)
                    // Once is enough: on a busy Mac a second look can take a light effect for a heavy one.
                    var checked = P.defaults.dictionary(forKey: "effectsChecked") as? [String: String] ?? [:]
                    checked[p.mark] = "\(p.level)"
                    P.defaults.set(checked, forKey: "effectsChecked")
                    self.load()
                }
                then(result)
            } }
        }
    }

    func remove(_ folder: URL) {
        try? Self.discard(folder)
        load()
    }

    /// The ones that come with Glow, to add or to learn from.
    static let offers: [(url: URL, m: Manifest)] = (Bundle.main.urls(forResourcesWithExtension: ending, subdirectory: "Effects") ?? [])
        .filter { $0.lastPathComponent != "Starter.\(ending)" }.sorted { $0.path < $1.path }
        .compactMap { u in (try? Manifest.read(Plugin.read(u).json)).map { (u, $0) } }

    /// A small effect of one's own to start from, opened in the Finder.
    func create() throws {
        let fm = FileManager.default
        guard let starter = Bundle.main.url(forResource: "Starter", withExtension: Self.ending, subdirectory: "Effects") else { return }
        try fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        var n = 1
        while fm.fileExists(atPath: Self.folder.appendingPathComponent("my-effect-\(n).\(Self.ending)").path) { n += 1 }
        let home = Self.folder.appendingPathComponent("my-effect-\(n).\(Self.ending)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: false)
        let json = try String(contentsOf: starter.appendingPathComponent(Plugin.files[0]), encoding: .utf8)
        try json.replacingOccurrences(of: "\"starter\"", with: "\"my-effect-\(UUID().uuidString.prefix(8).lowercased())\"").replacingOccurrences(of: "\"Starter\"", with: "\"My effect \(n)\"")
            .write(to: home.appendingPathComponent(Plugin.files[0]), atomically: true, encoding: .utf8)
        try String(contentsOf: starter.appendingPathComponent(Plugin.files[1]), encoding: .utf8).write(to: home.appendingPathComponent(Plugin.files[1]), atomically: true, encoding: .utf8)
        load()
        NSWorkspace.shared.activateFileViewerSelecting([home.appendingPathComponent(Plugin.files[1])])
    }

    /// While the settings are open, a saved file shows at once.
    func watch(_ on: Bool) {
        if !on { watcher = nil; return }
        guard watcher == nil else { return }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        watcher = FolderWatcher(Self.folder) { Plugins.shared.load() }
    }
}

/// Says when anything inside a folder changes.
@MainActor private final class FolderWatcher {
    private var stream: FSEventStreamRef?
    private let changed: @MainActor () -> Void

    init(_ folder: URL, _ changed: @escaping @MainActor () -> Void) {
        self.changed = changed
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            guard let info else { return }
            MainActor.assumeIsolated { Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().changed() }
        }, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.25, FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit { if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream) } }
}
