import Foundation

func assignmentChecks() -> [(String, Bool)] {
    let name = "pixeldish-display-test-\(UUID().uuidString)"
    let dir = FileManager.default.temporaryDirectory.appending(path: name)
    guard let defaults = UserDefaults(suiteName: name) else { return [("temporary storage", false)] }
    defer {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: dir)
    }
    var checks = [(String, Bool)]()
    let displayIDs = ["a", "b", "c"]
    var store = DisplayAssignments(defaults: defaults, photos: dir)
    let echo = WallpaperLook(["shape": "Echo"]), wake = WallpaperLook(["shape": "Wake"])
    checks.append(("first run leaves every display alone", store.shuffleTargets(displayIDs, target: nil).isEmpty))
    checks.append(("a new display inherits no wallpaper before apply", store.look(for: "b", main: "a") == nil))
    do {
        store.fallback = wake
        checks.append(("existing global config is used", store.look(for: "b", main: "a") == wake))
        try store.set(echo, for: "a", main: "a")
        checks.append(("follower tracks main", store.look(for: "b", main: "a") == echo))
        try store.set(wake, for: "b", main: "a")
        store = DisplayAssignments(defaults: defaults, photos: dir)
        checks.append(("independent display survives restart", store.look(for: "b", main: "a") == wake))
        checks.append(("new display follows current main", store.look(for: "c", main: "b") == wake))
        checks.append(("reordered display keeps own look", store.look(for: "a", main: "b") == echo))
        let targets = store.shuffleTargets(displayIDs, target: nil)
        checks.append(("all shuffle preserves links", targets == ["a", "b"]))
        checks.append(("targeted shuffle picks one", store.shuffleTargets(displayIDs, target: "c") == ["c"]))
        try store.set(nil, for: "b", main: "a")
        checks.append(("can link a display again", store.look(for: "b", main: "a") == echo))
        store.previous("b")
        checks.append(("previous restores independent assignment", store.look(for: "b", main: "a") == wake))
        store.previous("b")
        checks.append(("previous restores a link", store.followsMain("b", main: "a")))
        checks += try linkChecks(&store, echo: echo, wake: wake)
        checks += try photoChecks(defaults, dir: dir)
    } catch {
        checks.append(("assignment storage \(error)", false))
    }
    return checks
}

private func photoChecks(_ defaults: UserDefaults, dir: URL) throws -> [(String, Bool)] {
    let source = dir.appending(path: "family-photo.png")
    let photos = dir.appending(path: "Photos")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let pixels = [UInt8](repeating: 255, count: 16)
    guard let image = cgImage(pixels, w: 2, h: 2), writePNG(image, to: source) else { return [("test photo", false)] }
    let look = WallpaperLook(pattern: ["shape": "Echo"], photo: source)
    var store = DisplayAssignments(defaults: defaults, photos: photos)
    try store.set(look, for: "a", main: "a")
    try FileManager.default.removeItem(at: source)
    store = DisplayAssignments(defaults: defaults, photos: photos)
    guard let restored = store.look(for: "a", main: "a"), let photo = restored.photo else {
        return [("applied photo restored", false)]
    }
    var rejected = false
    do { try store.set(look, for: "a", main: "a") } catch { rejected = true }
    let recipe = KYAML.emit(withID(restored.pattern), line: true)
    let copyExists = photo != source && FileManager.default.isReadableFile(atPath: photo.path)
    let stillCurrent = store.look(for: "b", main: "a") == restored
    store.previous("a")
    return [
        (
            "applied photo survives restart without original",
            copyExists && restored.uniforms(w: 3, h: 2, time: 11).view.w == 1
        ),
        ("photo metadata is local", !recipe.contains("photo") && !recipe.contains(photo.lastPathComponent)),
        ("missing source leaves existing photo in place", rejected && stillCurrent),
        ("discarded local photo is cleaned up", !FileManager.default.fileExists(atPath: photo.path))
    ]
}

private func linkChecks(_ store: inout DisplayAssignments, echo: WallpaperLook, wake: WallpaperLook) throws
    -> [(String, Bool)] {
    try store.set(echo, for: "b", main: "a")
    let linked = store.followsMain("b", main: "a")
    store.useGlobal(echo, for: "a")
    store.fallback = wake
    let refreshed = store.look(for: "b", main: "a") == wake
    try store.set(WallpaperLook(["shape": "Kerr"]), for: "a", main: "a")
    store.previous("a")
    return [
        ("unchanged apply keeps a linked display", linked),
        ("new global pattern reaches linked display", refreshed),
        ("previous returns to the visible managed look", store.look(for: "a", main: "a") == wake)
    ]
}
