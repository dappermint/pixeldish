import CryptoKit
import Foundation

// A pattern is everything that decides the picture. Shape, dither and palette go
// by name, so the tables can grow without repointing anything saved or shared
let kPatternNumbers = ["pixelSize", "warp", "contrast", "grain", "vignette", "zoom", "spread", "speed"]

func normalizePattern(_ d: [String: Any]) -> [String: Any] {
    func pick(_ v: Any?, _ names: [String], _ fallback: Int) -> Int {
        if let s = v as? String { return names.firstIndex { $0.caseInsensitiveCompare(s) == .orderedSame } ?? fallback }
        if let n = v as? Int, names.indices.contains(n) { return n } // looks saved before 0.5 stored indices
        return fallback
    }
    func num(_ v: Any?) -> Double? {
        let n = (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init)
        return n?.isFinite == true ? n : nil
    }
    func rounded(_ x: Double) -> Double { (x * 10_000).rounded() / 10_000 }
    func clamp(_ x: Double, _ r: ClosedRange<Double>) -> Double { rounded(min(max(x, r.lowerBound), r.upperBound)) }
    let shape = pick(d["shape"], kShapeNames, 0)
    let palettes = kPalettes.map(\.0) + (kPalettes.last?.0 == "Custom" ? [] : ["Custom"])
    var p: [String: Any] = [
        "shape": kShapeNames[shape],
        "dither": kDitherNames[pick(d["dither"], kDitherNames, 3)],
        "palette": palettes[pick(d["paletteName"] ?? d["palette"], palettes, 1)],
        "colors": Int(clamp(num(d["colors"]) ?? 5, 2 ... 5)),
        "invert": (d["invert"] as? Bool) ?? false,
        "seed": clamp(num(d["seed"]) ?? 0, 0 ... 1_000)
    ]
    for k in kPatternNumbers {
        p[k] = clamp(num(d[k]) ?? (Pref.base[k] as? Double ?? 0), kRanges[k] ?? 0 ... 1)
    }
    let given = d["params"] as? [String: Any] ?? [:]
    let ps = shapeParams(shape)
    if !ps.isEmpty {
        p["params"] = Dictionary(uniqueKeysWithValues: ps.map { param in
            (param.key, rounded(param.resolved(num(given[param.key]) ?? param.def)))
        })
    }
    // a Custom palette travels with its colours, or it means something else on every machine
    if p["palette"] as? String == "Custom" {
        let hex = (d["custom"] as? [String])?.compactMap(rgb) ?? PhotoPalette.stored()
        if let hex, hex.count == 5 { p["custom"] = hex.map(hexString) } else { p["palette"] = palettes[1] }
    }
    if let name = d["name"] as? String, !name.isEmpty { p["name"] = name }
    return p
}

func rgb(_ s: String) -> SIMD3<Float>? {
    guard s.count == 7, s.hasPrefix("#"), s.dropFirst().allSatisfy(\.isHexDigit),
          let v = UInt32(s.dropFirst(), radix: 16)
    else { return nil }
    return SIMD3(Float(v >> 16 & 255), Float(v >> 8 & 255), Float(v & 255)) / 255
}

func hexString(_ c: SIMD3<Float>) -> String {
    let b = (c * 255).rounded(.toNearestOrAwayFromZero)
    return String(format: "#%02x%02x%02x", Int(b.x), Int(b.y), Int(b.z))
}

// same picture, same id, on any machine: a UUIDv5 of the canonical one-line
// KYAML. The name is left out, so renaming keeps the id
private let kPatternNamespace: uuid_t = ( // 5d1f6b0e-6c9a-4a51-9f43-2e7f0c8d9a17
    0x5D, 0x1F, 0x6B, 0x0E, 0x6C, 0x9A, 0x4A, 0x51, 0x9F, 0x43, 0x2E, 0x7F, 0x0C, 0x8D, 0x9A, 0x17
)

func patternID(_ p: [String: Any]) -> String {
    var c = normalizePattern(p)
    c["name"] = nil
    let data = withUnsafeBytes(of: kPatternNamespace) { Data($0) } + Data(KYAML.emit(c, line: true).utf8)
    var h = Array(Insecure.SHA1.hash(data: data).prefix(16))
    h[6] = h[6] & 0x0F | 0x50
    h[8] = h[8] & 0x3F | 0x80
    return h.withUnsafeBytes { UUID(uuid: $0.load(as: uuid_t.self)) }.uuidString.lowercased()
}

func withID(_ p: [String: Any]) -> [String: Any] {
    var n = normalizePattern(p)
    n["id"] = patternID(n)
    return n
}

func currentPattern() -> [String: Any] {
    let d = Pref.d, shape = d.integer(forKey: "shape")
    var raw: [String: Any] = [
        "shape": shape, "dither": d.integer(forKey: "dither"),
        "palette": kPalettes[min(max(d.integer(forKey: "palette"), 0), kPalettes.count - 1)].0,
        "colors": d.integer(forKey: "colors"), "invert": d.bool(forKey: "invert"), "seed": d.double(forKey: "seed")
    ]
    for k in kPatternNumbers {
        raw[k] = d.double(forKey: k)
    }
    raw["params"] = Dictionary(uniqueKeysWithValues: shapeParams(shape).map { (
        $0.key,
        d.double(forKey: paramKey(shape, $0))
    ) })
    return withID(raw)
}

func applyPattern(_ raw: [String: Any]) {
    let p = normalizePattern(raw), d = Pref.d
    if let hex = p["custom"] as? [String] { PhotoPalette.save(hex.compactMap(rgb)) }
    let shape = kShapeNames.firstIndex(of: p["shape"] as? String ?? "") ?? 0
    d.set(shape, forKey: "shape")
    d.set(kDitherNames.firstIndex(of: p["dither"] as? String ?? "") ?? 3, forKey: "dither")
    d.set(paletteIndex(p["palette"] as? String ?? "") ?? 1, forKey: "palette")
    for k in kPatternNumbers + ["colors", "invert", "seed"] {
        d.set(p[k], forKey: k)
    }
    for (k, v) in p["params"] as? [String: Any] ?? [:] {
        d.set(v, forKey: "\(shapeName(shape).lowercased()).\(k)")
    }
    d.set(false, forKey: "isPhoto")
}

// Render the merged view. Persist only changes that belong to the user.
enum Config {
    static let settingKeys = ["animate", "hyper", "autoShuffle", "shuffleSavedOnly"]
    static var userURL: URL {
        let env = ProcessInfo.processInfo.environment
        let base = env["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("pixeldish/config.kyaml")
    }

    static let managedURL = URL(
        fileURLWithPath: ProcessInfo.processInfo.environment["PIXELDISH_MANAGED_CONFIG"]
            ?? "/etc/pixeldish/config.kyaml"
    )
    private static var files = ConfigFiles(userURL: userURL, managedURL: managedURL)
    static var managedIDs: Set<String> { files.managedIDs }
    static var hasPattern: Bool { files.pattern != nil }
    static var lastError: String? { files.lastError }

    static func resolve(_ v: Any?, _ saved: [[String: Any]]) -> [String: Any]? {
        if let m = v as? [String: Any] {
            return !m.isEmpty && patternProblems(m).isEmpty ? m : nil
        }
        guard let s = (v as? String)?.lowercased() else { return nil }
        return saved.first { $0["id"] as? String == s }
    }

    static func setPattern(_ pattern: [String: Any]) {
        files.setPattern(pattern)
        applyPattern(pattern)
        Pref.d.set(files.pattern?["id"], forKey: "patternID")
    }

    // Registration supplies a shape even on a clean install. Only migrate a real
    // pre-KYAML choice, once, before a managed look can populate the defaults.
    private static func legacyDocument() -> [String: Any]? {
        let d = Pref.d, app = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        guard !d.bool(forKey: "loadedKYAML"), let domain = d.persistentDomain(forName: app) else { return nil }
        var doc: [String: Any] = [:]
        if domain["shape"] != nil || domain["patternID"] != nil { doc["pattern"] = currentPattern() }
        if domain["saved"] != nil { doc["saved"] = savedLooks() }
        let settings = domain.filter { settingKeys.contains($0.key) }
        if !settings.isEmpty { doc["settings"] = settings }
        return doc.isEmpty ? nil : doc
    }

    @discardableResult static func load() -> Bool {
        guard let view = files.load(legacy: legacyDocument()) else { return false }
        if !Pref.d.bool(forKey: "loadedKYAML") { Pref.d.set(true, forKey: "loadedKYAML") }
        for (key, value) in view.settings where Pref.d.bool(forKey: key) != value {
            Pref.d.set(value, forKey: key)
        }
        // Keep hand-edited files untouched until a save makes the library authoritative.
        storeLooks(Pref.d.bool(forKey: "seededLibrary") ? view.saved : WallpaperLook.addingStarters(to: view.saved))
        if let pattern = files.pattern { applyPattern(pattern) }
        Pref.d.set(files.pattern?["id"], forKey: "patternID")
        return true
    }

    static func save(library: [[String: Any]]? = nil) {
        let settings = Dictionary(uniqueKeysWithValues: settingKeys.map { ($0, Pref.d.bool(forKey: $0)) })
        files.save(settings: settings, saved: library ?? savedLooks())
        guard files.lastError == nil else { return }
        if let library { storeLooks(library) }
        Pref.d.set(true, forKey: "seededLibrary")
    }

    @discardableResult static func poll() -> Bool { files.changed && load() }
}

struct ConfigFiles {
    let userURL: URL, managedURL: URL
    private(set) var managedIDs = Set<String>()
    private(set) var pattern: [String: Any]?
    private(set) var lastError: String?

    private var localPattern: [String: Any]?
    private var hiddenLooks: [[String: Any]] = []
    private var managedKeys = Set<String>()
    private var hiddenSettings: [String: Bool] = [:]
    private var lastWritten: String?
    private var stamps = ["", ""]
    private var readFailed = true

    init(userURL: URL, managedURL: URL) {
        self.userURL = userURL
        self.managedURL = managedURL
    }

    mutating func setPattern(_ raw: [String: Any]) {
        localPattern = withID(raw)
        pattern = localPattern
    }

    private func read(_ url: URL) throws -> [String: Any]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let text = try String(contentsOf: url, encoding: .utf8)
        guard let doc = try KYAML.parse(text) as? [String: Any],
              doc["saved"] == nil || doc["saved"] is [[String: Any]],
              doc["settings"] == nil || doc["settings"] is [String: Bool]
        else { throw KYAML.Bad(description: "Invalid configuration in \(url.lastPathComponent)") }
        return doc
    }

    mutating func load(
        legacy: @autoclosure () -> [String: Any]? = nil
    ) -> (settings: [String: Bool], saved: [[String: Any]])? {
        stamps = fileStamps
        do {
            let managed = try read(managedURL) ?? [:]
            let user = try read(userURL)
            let local = user ?? legacy()
            let base = Pref.base.compactMapValues { $0 as? Bool }
            let settings = local?["settings"] as? [String: Bool] ?? [:]
            let forced = managed["settings"] as? [String: Bool] ?? [:]
            let effective = base.merging(settings) { $1 }.merging(forced) { $1 }
                .filter { Config.settingKeys.contains($0.key) }

            let mine = (local?["saved"] as? [[String: Any]] ?? []).map(withID)
            let shared = (managed["saved"] as? [[String: Any]] ?? []).map(withID)
            var seen = Set<String>()
            let saved = (shared + mine).filter { seen.insert($0["id"] as? String ?? "").inserted }
            let own = try resolve(local?["pattern"], saved)
            let active = try resolve(managed["pattern"], saved) ?? own

            managedIDs = Set(shared.compactMap { $0["id"] as? String })
            hiddenLooks = mine.filter { managedIDs.contains($0["id"] as? String ?? "") }
            managedKeys = Set(forced.keys)
            hiddenSettings = settings.filter { managedKeys.contains($0.key) }
            localPattern = own
            pattern = active
            readFailed = false
            lastError = nil
            if user == nil, local != nil {
                // Persist legacy choices before replacing defaults with the merged view.
                lastWritten = nil
                save(settings: effective, saved: saved)
                guard lastError == nil else { return nil }
            } else {
                // Keep hand-edited files byte-for-byte until something actually changes.
                lastWritten = contents(settings: effective, saved: saved)
            }
            return (effective, saved)
        } catch {
            readFailed = true
            lastError = "Couldn't read Pixeldish settings. \(error)"
            return nil
        }
    }

    private func resolve(_ value: Any?, _ saved: [[String: Any]]) throws -> [String: Any]? {
        guard let value else { return nil }
        // Old configs use numeric indices and are normalized on load.
        if let pattern = value as? [String: Any] { return withID(pattern) }
        guard let found = Config.resolve(value, saved) else { throw KYAML.Bad(description: "Unknown saved pattern") }
        return found
    }

    private func contents(settings: [String: Bool], saved: [[String: Any]]) -> String {
        let local = saved.filter { !managedIDs.contains($0["id"] as? String ?? "") }.map(withID)
        var doc: [String: Any] = [
            "settings": settings.filter { !managedKeys.contains($0.key) }.merging(hiddenSettings) { $1 },
            "saved": local + hiddenLooks
        ]
        doc["pattern"] = localPattern
        return "# Pixeldish settings. /etc/pixeldish/config.kyaml takes precedence.\n" + KYAML.emit(doc) + "\n"
    }

    mutating func save(settings: [String: Bool], saved: [[String: Any]]) {
        guard !readFailed else { return }
        let text = contents(settings: settings, saved: saved)
        lastError = nil
        guard text != lastWritten else { return }
        guard stamp(userURL) == stamps[0] else {
            lastError = "Pixeldish settings changed on disk. Wait for the reload and try again."
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: userURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: userURL, atomically: true, encoding: .utf8)
            lastWritten = text
            stamps[0] = stamp(userURL)
        } catch {
            lastError = "Couldn't save Pixeldish settings. \(error.localizedDescription)"
        }
    }

    // Nix swaps the /etc symlink instead of touching a file.
    private func stamp(_ url: URL) -> String {
        let r = url.resolvingSymlinksInPath()
        let info = try? FileManager.default.attributesOfItem(atPath: r.path)
        let inode = info?[.systemFileNumber] as? NSNumber
        let m = info?[.modificationDate] as? Date
        return "\(r.path)@\(inode?.uint64Value ?? 0)@\(m?.timeIntervalSince1970 ?? 0)"
    }

    private var fileStamps: [String] { [stamp(userURL), stamp(managedURL)] }
    var changed: Bool { fileStamps != stamps }
}

// --check lets Nix catch a typo before Pixeldish falls back to a default.
func patternProblems(_ d: [String: Any]) -> [String] {
    let known = Set(KYAML.order + ["paletteName"]).subtracting(["settings", "pattern", "saved"])
    var out = d.keys.filter { !known.contains($0) }.map { "unknown key \($0)" }
    func named(_ key: String, _ names: [String]) -> Int? {
        guard let value = d[key] else { return nil }
        if let s = value as? String,
           let index = names.firstIndex(where: { $0.caseInsensitiveCompare(s) == .orderedSame }) {
            return index
        }
        if let i = value as? Int, names.indices.contains(i) { return i }
        out.append("unknown \(key) \"\(value)\" (one of: \(names.joined(separator: ", ")))")
        return nil
    }
    let shape = named("shape", kShapeNames)
    _ = named("dither", kDitherNames)
    let palettes = kPalettes.map(\.0).filter { $0 != "Custom" } + ["Custom"]
    let palette = named(d["paletteName"] == nil ? "palette" : "paletteName", palettes)
    if palette == palettes.count - 1 || d["custom"] != nil {
        let stops = d["custom"] as? [String] ?? []
        if stops.count != 5 || !stops.allSatisfy({ rgb($0) != nil }) {
            out.append("custom requires five #RRGGBB colours")
        }
    }
    if let value = d["invert"], !(value is Bool) { out.append("invert requires true or false") }
    for key in kPatternNumbers + ["seed", "colors"] {
        guard let value = d[key] else { continue }
        let range = kRanges[key] ?? (key == "seed" ? 0 ... 1_000 : 2 ... 5)
        if !validNumber(value, in: range, integer: key == "colors") {
            out.append("\(key) \(value) outside \(range)")
        }
    }
    if let value = d["params"], !(value is [String: Any]) { out.append("params requires a map") }
    for (key, value) in d["params"] as? [String: Any] ?? [:] {
        guard let shape, let p = shapeParams(shape).first(where: { $0.key == key }) else {
            out.append("\(d["shape"] ?? "?") has no param \(key)")
            continue
        }
        if !validNumber(value, in: p.range, integer: p.choices != nil) {
            out.append("\(key) requires \(p.choices == nil ? "a number" : "an integer") in \(p.range)")
        }
    }
    return out
}

private func validNumber(_ value: Any, in range: ClosedRange<Double>, integer: Bool = false) -> Bool {
    guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return false }
    let v = n.doubleValue
    return v.isFinite && range.contains(v) && (!integer || v.rounded() == v)
}

func checkConfig(_ path: String) -> Bool {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
        print("\(path): cannot read")
        return false
    }
    do {
        guard let m = try KYAML.parse(text) as? [String: Any] else { throw KYAML.Bad(description: "not a map") }
        let list = m["saved"] as? [Any] ?? []
        let saved = list.compactMap { $0 as? [String: Any] }
        var ps = m["shape"] != nil ? [m] : saved
        var bad = m["shape"] == nil ? m.keys.filter { !["settings", "pattern", "saved"].contains($0) }
            .map { "unknown key \($0)" } : []
        if saved.count < list.count { bad.append("saved takes patterns, not ids") }
        if let p = m["pattern"] as? [String: Any] { ps.insert(p, at: 0) }
        if let id = m["pattern"] as? String, Config.resolve(id, saved.map(withID)) == nil {
            bad.append("pattern \(id) is not the id of a saved pattern")
        }
        for p in ps {
            let probs = patternProblems(p)
            bad += probs
            if probs.isEmpty { print("\(patternID(p))  \(p["name"] as? String ?? p["shape"] as? String ?? "")") }
        }
        for b in bad {
            print("\(path): \(b)")
        }
        return bad.isEmpty
    } catch {
        print("\(path): \(error)")
        return false
    }
}
