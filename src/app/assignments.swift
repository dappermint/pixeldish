import Foundation

// Absence of a display override means "follow the main display". Keep this
// machine-specific information out of config.kyaml and shared pattern IDs.
struct DisplayAssignments {
    private typealias Entry = [String: Any]
    private let defaults: UserDefaults
    private let photos: URL
    private var stacks: [String: [Entry]]
    var fallback: WallpaperLook?

    // The last main generator also lives in KYAML. Reloading its managed or
    // hand-edited pattern must not overwrite private photos or other monitors.
    mutating func useGlobal(_ look: WallpaperLook, for id: String) {
        fallback = look
        defaults.set(id, forKey: "patternDisplay")
    }

    init(
        defaults: UserDefaults = Pref.d,
        photos: URL = URL.applicationSupportDirectory.appending(path: "Pixeldish/Photos")
    ) {
        self.defaults = defaults
        self.photos = photos
        stacks = defaults.dictionary(forKey: "displayLooks") as? [String: [Entry]] ?? [:]
    }

    func followsMain(_ id: String, main: String) -> Bool {
        id != main && explicit(id) == nil
    }

    private func explicit(_ id: String) -> WallpaperLook? {
        if id == defaults.string(forKey: "patternDisplay"), let fallback { return fallback }
        guard let entry = stacks[id]?.last, let pattern = entry["pattern"] as? Entry else { return nil }
        let file = (entry["photo"] as? String).flatMap(UUID.init(uuidString:))
        return WallpaperLook(pattern: pattern, photo: file.map { photos.appending(path: $0.uuidString) })
    }

    func look(for id: String, main: String) -> WallpaperLook? {
        explicit(id) ?? explicit(main) ?? fallback
    }

    // An all-displays shuffle advances each independent look once. A targeted
    // shuffle is an explicit edit, so it can split a follower from the main one.
    func shuffleTargets(_ displays: [String], target: String?) -> [String] {
        guard let main = displays.first else { return [] }
        if let target { return displays.contains(target) ? [target] : [] }
        return displays.filter { !followsMain($0, main: main) && look(for: $0, main: main) != nil }
    }

    func canGoBack(_ id: String) -> Bool { (stacks[id]?.count ?? 0) > 1 }

    mutating func previous(_ id: String) {
        guard canGoBack(id) else { return }
        let old = stacks[id]?.removeLast()
        persist(id, discarding: old)
    }

    mutating func set(_ look: WallpaperLook?, for id: String, main: String) throws {
        if let look, self.look(for: id, main: main) == look { return }
        var entry = Entry()
        if let look {
            entry["pattern"] = normalizePattern(look.pattern)
            if let photo = look.photo { entry["photo"] = try keepPhoto(photo) }
        }
        var stack = stacks[id] ?? []
        if let fallback, defaults.string(forKey: "patternDisplay") == id {
            _ = stack.popLast()
            stack.append(["pattern": fallback.pattern])
        } else if stack.isEmpty, id == main, let fallback {
            stack.append(["pattern": fallback.pattern])
        }
        if stack.isEmpty, id != main, self.look(for: main, main: main) != nil { stack.append([:]) }
        stack.append(entry)
        let removed = stack.count > 25 ? stack.removeFirst() : nil
        stacks[id] = stack
        persist(id, discarding: removed)
    }

    private func keepPhoto(_ source: URL) throws -> String {
        let fm = FileManager.default
        guard fm.isReadableFile(atPath: source.path) else { throw CocoaError(.fileReadNoSuchFile) }
        if source.deletingLastPathComponent().standardizedFileURL.path == photos.standardizedFileURL.path,
           let uuid = UUID(uuidString: source.lastPathComponent) { return uuid.uuidString }
        try fm.createDirectory(at: photos, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let name = UUID().uuidString
        try fm.copyItem(at: source.resolvingSymlinksInPath(), to: photos.appending(path: name))
        return name
    }

    private func persist(_ id: String, discarding old: Entry?) {
        if defaults.string(forKey: "patternDisplay") == id { defaults.removeObject(forKey: "patternDisplay") }
        defaults.set(stacks, forKey: "displayLooks")
        guard let name = old?["photo"] as? String, let uuid = UUID(uuidString: name),
              !stacks.values.contains(where: { $0.contains { $0["photo"] as? String == name } })
        else { return }
        try? FileManager.default.removeItem(at: photos.appending(path: uuid.uuidString))
    }
}
