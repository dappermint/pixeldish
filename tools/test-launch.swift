import AppKit

// Give both copies a fresh identity and no saver or wallpaper configuration.
// The user's running Pixeldish, preferences and drafts stay out of the test.
let fm = FileManager.default
let id = "lgbt.dappy.pixeldish.test-\(UUID().uuidString)"
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let dir = source.deletingLastPathComponent().appending(path: id)
let binary = "Contents/MacOS/Pixeldish"
var processes: [Process] = []

func start(_ url: URL, _ args: String...) throws -> Process {
    let process = Process()
    process.executableURL = url
    process.arguments = args
    process.environment = [
        "CFFIXED_USER_HOME": dir.path, "XDG_CONFIG_HOME": dir.path,
        "PIXELDISH_MANAGED_CONFIG": dir.appending(path: "missing").path
    ]
    try process.run()
    processes.append(process)
    return process
}

func check(_ message: String, _ ok: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(8)
    while !ok() {
        if Date() >= deadline { throw NSError(domain: message, code: 1) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
}

func expectSuccess(_ process: Process) throws {
    try check("Expected a successful exit from \(process.arguments ?? [])") {
        !process.isRunning && process.terminationStatus == 0
    }
}

func testLaunch() throws {
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer {
        for process in processes where process.isRunning {
            process.terminate()
        }
        try? fm.removeItem(at: dir)
    }
    let store = dir.appending(path: "Store.app")
    let apps = dir.appending(path: "Applications.app")
    try fm.copyItem(at: source, to: store)
    try fm.removeItem(at: store.appending(path: "Contents/Resources/Pixeldish.saver"))
    try expectSuccess(start(
        URL(fileURLWithPath: "/usr/bin/plutil"),
        "-replace",
        "CFBundleIdentifier",
        "-string",
        id,
        store.appending(path: "Contents/Info.plist").path
    ))
    try expectSuccess(start(URL(fileURLWithPath: "/usr/bin/codesign"), "-fs", "-", store.path))
    try fm.copyItem(at: store, to: apps)

    let original = try start(store.appending(path: binary), "--background")
    func hasPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: original.processIdentifier) else { return false }
        return app.isFinishedLaunching && app.activationPolicy == policy
    }
    try check("Background copy did not start") { hasPolicy(.accessory) }
    try expectSuccess(start(apps.appending(path: binary), "--background"))
    try check("A second background launch showed the editor") { hasPolicy(.accessory) }
    try expectSuccess(start(apps.appending(path: binary)))
    try check("Interactive launch did not reopen the original editor") { hasPolicy(.regular) }
    print("One Pixeldish process handled both launch paths")
}

do {
    try testLaunch()
} catch {
    print("Launch test failed. \(error)")
    exit(EXIT_FAILURE)
}
