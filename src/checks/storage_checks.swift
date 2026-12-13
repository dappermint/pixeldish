import Foundation

func storageChecks() -> [(String, Bool)] {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: dir) }
    let user = dir.appendingPathComponent("user.kyaml")
    let nix = dir.appendingPathComponent("managed.kyaml")
    var files = ConfigFiles(userURL: user, managedURL: nix)
    var out: [(String, Bool)] = []
    do {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let fresh = files.load() else { return [("empty config loads", false)] }
        files.save(settings: fresh.settings, saved: [])
        out.append(("a new user has no wallpaper", files.pattern == nil && !fm.fileExists(atPath: user.path)))
        try "{settings: {animate: false}}".write(to: user, atomically: true, encoding: .utf8)
        out.append(("settings-only change is detected", files.changed))
        guard let view = files.load() else { return [("settings-only config loads", false)] }
        files.save(settings: view.settings.merging(["hyper": true]) { $1 }, saved: [])
        let text = try String(contentsOf: user, encoding: .utf8)
        out.append(("saving settings never picks a wallpaper", !files.changed && !text.contains("pattern:")))
        try fm.removeItem(at: user)
        let old = files.load(legacy: ["pattern": ["shape": 16]])
        out.append((
            "a legacy wallpaper survives migration",
            old != nil && files.pattern?["shape"] as? String == "Kerr"
        ))
        out += try managedChecks(&files)
        out += try retryChecks(files.userURL, files.managedURL)
    } catch {
        out.append(("temporary configuration: \(error)", false))
    }
    let stops = ["#123456", "#fedcba", "#000000", "#aaaaaa", "#ffffff"]
    let valid: [String: Any] = ["palette": "Custom", "custom": stops]
    out.append(("a portable palette pastes", Config.resolve(valid, []) != nil))
    let bad: [String: Any] = ["palette": "Custom", "custom": Array(stops.dropLast()) + ["#+12345"], "colors": 19]
    out.append((
        "reject malformed pasted palette and count",
        patternProblems(bad).count == 2 && Config.resolve(bad, []) == nil
    ))
    return out
}

private func managedChecks(_ files: inout ConfigFiles) throws -> [(String, Bool)] {
    let local = #"{settings: {animate: false}, pattern: {shape: "Drift"}, saved: [{name: "Mine", shape: "Kerr"}]}"#
    let nix = #"{settings: {animate: true}, pattern: {shape: "Wake"}, saved: [{name: "Shared", shape: "Kerr"}]}"#
    try FileManager.default.removeItem(at: files.userURL)
    try nix.write(to: files.managedURL, atomically: true, encoding: .utf8)
    guard let only = files.load() else { return [("managed-only config loads", false)] }
    files.save(settings: only.settings.merging(["hyper": true]) { $1 }, saved: only.saved)
    let written = try String(contentsOf: files.userURL, encoding: .utf8)
    let isolated = !written.contains("pattern:") && !written.contains("Shared") && !written.contains("animate:")
    try local.write(to: files.userURL, atomically: true, encoding: .utf8)
    guard let view = files.load() else { return [("managed config loads", false)] }
    let active = files.pattern?["shape"] as? String == "Wake"
        && view.settings["animate"] == true && view.saved.count == 1
    files.save(settings: view.settings, saved: view.saved)
    let unchanged = try String(contentsOf: files.userURL, encoding: .utf8) == local
    let settings = view.settings.merging(["hyper": true]) { $1 }
    files.save(settings: settings, saved: view.saved)
    let retained = try String(contentsOf: files.userURL, encoding: .utf8).contains("Drift")
    files.setPattern(["shape": "Pulsar"])
    files.save(settings: settings, saved: view.saved)
    let selected = files.pattern?["shape"] as? String == "Pulsar"
    _ = files.load()
    let managed = files.pattern?["shape"] as? String == "Wake"
    try FileManager.default.removeItem(at: files.managedURL)
    let restored = files.load()
    return [
        ("saving local settings does not copy managed values", isolated),
        ("managed values win without rewriting local values", active && unchanged && retained),
        ("managed look wins on reload after manual apply", selected && managed),
        (
            "Nix removal restores local pattern, settings and saved name",
            files.pattern?["shape"] as? String == "Pulsar"
                && restored?.settings["animate"] == false && restored?.saved.first?["name"] as? String == "Mine"
        )
    ]
}

private func retryChecks(_ blocker: URL, _ managed: URL) throws -> [(String, Bool)] {
    // A regular file in place of the parent directory makes a write fail even as root.
    let fm = FileManager.default, url = blocker.appendingPathComponent("config.kyaml")
    var files = ConfigFiles(userURL: url, managedURL: managed)
    _ = files.load()
    files.setPattern(["shape": "Kerr"])
    files.save(settings: [:], saved: [])
    let failed = files.lastError != nil
    try fm.removeItem(at: blocker)
    files.save(settings: [:], saved: [])
    let recovered = files.lastError == nil && fm.fileExists(atPath: url.path)
    try "{broken".write(to: url, atomically: true, encoding: .utf8)
    files.save(settings: ["hyper": true], saved: [])
    let protected = files.changed && files.lastError != nil
    let blocked = files.load() == nil && files.lastError != nil
    files.save(settings: ["hyper": true], saved: [])
    let untouched = try String(contentsOf: url, encoding: .utf8) == "{broken"
    return [
        ("unchanged data retries after a failed save", failed && recovered),
        ("pending external edits win over stale saves", protected),
        ("a broken external edit is preserved", blocked && untouched)
    ]
}
