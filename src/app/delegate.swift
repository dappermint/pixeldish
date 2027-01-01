import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let wall = WallpaperController()
    var assignments = DisplayAssignments()
    var displays = [DisplayChoice]()
    var status: NSStatusItem?
    var editor: NSWindow?
    var settings: NSWindow?
    var model: EditorModel?
    var lastShuffle = Date()
    var lastError: String?
    private var animationTimer: Timer?
    private var pendingTick = false
    private let probe = ProcessInfo.processInfo.environment["PIXELDISH_PROBE"] != nil
    private var launchPort: CFMessagePort?

    var mainID: String { displays.first?.id ?? "" }
    var live: Bool { Pref.d.bool(forKey: "animate") && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    func applicationDidFinishLaunching(_ n: Notification) {
        let background = backgroundLaunch
        if !probe { claimInstance(background: background) }
        Pref.register()
        NSApp.setActivationPolicy(.accessory)
        if probe {
            wall.update(Dictionary(uniqueKeysWithValues: WallpaperController.displays.map {
                ($0.id, WallpaperLook(currentPattern()))
            }))
        } else {
            Config.load()
            buildMenus()
            buildStatusItem()
            installSaver()
            wall.onError = { [weak self] in self?.report($0) }
            loadConfig()
            observeDisplays()
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
            if !background { openEditor() }
        }
        for name in [
            NSWindow.didChangeOcclusionStateNotification,
            .NSProcessInfoPowerStateDidChange,
            UserDefaults.didChangeNotification
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // A look can write many defaults and order windows in the same turn.
                // Wait for the surface list to settle before rescheduling it.
                guard let self, !pendingTick else { return }
                pendingTick = true
                DispatchQueue.main.async {
                    self.pendingTick = false
                    self.tick()
                }
            }
        }
        tick()
    }

    // Nix starts the store binary, but launchers open a separate copy in Applications.
    // One named port owns the session and queues editor requests even during startup.
    private func claimInstance(background: Bool) {
        let id = Bundle.main.bundleIdentifier ?? "lgbt.dappy.pixeldish"
        let name = "\(id).openEditor" as CFString
        // Retry if another copy starts or quits between lookup and registration.
        for _ in 0 ..< 2 {
            if let owner = CFMessagePortCreateRemote(nil, name) {
                if background { exit(EXIT_SUCCESS) }
                NSApp.yieldActivation(toApplicationWithBundleIdentifier: id)
                if CFMessagePortSendRequest(owner, 0, nil, 1, 0, nil, nil) == kCFMessagePortSuccess {
                    exit(EXIT_SUCCESS)
                }
            } else if let port = CFMessagePortCreateLocal(nil, name, { _, _, _, _ in
                (NSApp.delegate as? AppDelegate)?.openEditor()
                return nil
            }, nil, nil) {
                launchPort = port
                CFMessagePortSetDispatchQueue(port, .main)
                return
            }
        }
        NSLog("Could not open the Pixeldish editor or register its launch port.")
        exit(EXIT_FAILURE)
    }

    private var backgroundLaunch: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return CommandLine.arguments.contains("--background")
            || event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == keyAELaunchedAsLogInItem
            || event?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openEditor()
        return false
    }

    private func tick() {
        let interval = wall.tick(live: live, hyper: Pref.d.bool(forKey: "hyper"))
        guard interval != animationTimer?.timeInterval else { return }
        animationTimer?.invalidate()
        animationTimer = interval.map { delay in
            Timer.scheduledTimer(withTimeInterval: delay, repeats: true) { [weak self] _ in self?.tick() }
        }
    }

    private func poll() {
        if Config.poll() { loadConfig() }
        if let error = Config.lastError, error != lastError { report(error) }
        shuffleIfDue()
    }

    private func observeDisplays() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.updateDisplays() }
        let sync: (Notification) -> Void = { [weak self] _ in
            guard let self, live else { return }
            wall.syncDesktop()
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main, using: sync
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: sync
        )
    }

    private func loadConfig() {
        assignments.fallback = Config.hasPattern ? WallpaperLook(currentPattern()) : nil
        updateDisplays()
        if let error = Config.lastError { report(error) }
    }

    func report(_ error: String) {
        lastError = error
        model?.message = error
        status?.button?.toolTip = error
    }

    func updateDisplays() {
        displays = WallpaperController.displays
        let looks = Dictionary(uniqueKeysWithValues: displays.compactMap { screen in
            assignments.look(for: screen.id, main: mainID).map { (screen.id, $0) }
        })
        wall.update(looks)
        tick()
        refreshEditorDisplays()
    }

    func refreshEditorDisplays() {
        guard let model else { return }
        model.displays = displays
        if !displays.contains(where: { $0.id == model.selectedID }) {
            selectDisplay(mainID, keepingPreview: model.isDirty)
        } else if !model.isDirty {
            revertDraft()
        } else {
            model.mirrored = assignments.followsMain(model.selectedID, main: mainID)
        }
    }

    func selectDisplay(_ id: String, keepingPreview: Bool = false) {
        guard let model, displays.contains(where: { $0.id == id }) else { return }
        let look = assignments.look(for: id, main: mainID)
            ?? savedLooks().first.map(WallpaperLook.init) ?? WallpaperLook(pattern: [:])
        model.load(look, displayID: id, keepingPreview: keepingPreview)
        model.mirrored = assignments.followsMain(id, main: mainID)
        if let photo = model.draft.photo, !FileManager.default.isReadableFile(atPath: photo.path) {
            model.message = "The local photo is missing. Choose it again or select a different pattern."
        }
    }

    @objc func revertDraft() {
        if let model { selectDisplay(model.selectedID) }
    }

    @objc func openEditor() {
        NSApp.setActivationPolicy(.regular)
        if editor == nil {
            let model = EditorModel()
            self.model = model
            model.app = self
            model.displays = displays
            let selected = Pref.d.string(forKey: "selectedDisplay")
            selectDisplay(displays.first(where: { $0.id == selected })?.id ?? mainID)
            if let lastError { model.message = lastError }
            let window = NSWindow(contentViewController: NSHostingController(rootView: EditorView(model: model)))
            window.title = "Pixeldish"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(NSSize(width: 880, height: 720))
            window.center()
            window.setFrameAutosaveName("Pixeldish Editor")
            editor = window
        }
        editor?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func openSettings() {
        NSApp.setActivationPolicy(.regular)
        if settings == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settings = window
        }
        settings?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        window === editor ? model?.undoManager : nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === editor {
            Pref.d.set(model?.selectedID, forKey: "selectedDisplay")
            editor = nil
            model = nil
        }
        if window === settings { settings = nil }
        if editor == nil, settings == nil { NSApp.setActivationPolicy(.accessory) }
    }
}

extension AppDelegate {
    // the screen saver ships inside the app and is copied over whenever the
    // bundled build differs, so updating the app updates the saver too
    func installSaver() {
        guard let src = Bundle.main.url(forResource: "Pixeldish", withExtension: "saver") else { return }
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Screen Savers")
        let dst = dir.appendingPathComponent("Pixeldish.saver")
        guard !fm.contentsEqual(atPath: src.path, andPath: dst.path) else { return }
        // A failed update should leave the installed saver in place.
        let copy = dir.appendingPathComponent(".Pixeldish-\(UUID().uuidString).saver")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try fm.copyItem(at: src, to: copy)
            prepareSaver(copy)
            if fm.fileExists(atPath: dst.path) {
                _ = try fm.replaceItemAt(dst, withItemAt: copy)
            } else {
                try fm.moveItem(at: copy, to: dst)
            }
        } catch {
            try? fm.removeItem(at: copy)
            report("Couldn’t install the screen saver. \(error.localizedDescription)")
        }
    }

    private func prepareSaver(_ dst: URL) {
        let fm = FileManager.default
        // copyItem keeps the quarantine a brew/dmg install put on the app, and
        // the screen saver host won't load a quarantined ad-hoc bundle. A copy
        // out of the nix store is read-only, which would block the next update
        let paths = [dst.path] + (fm.subpaths(atPath: dst.path) ?? []).map { dst.path + "/" + $0 }
        for p in paths {
            removexattr(p, "com.apple.quarantine", XATTR_NOFOLLOW)
            var st = stat()
            if lstat(p, &st) == 0 { chmod(p, st.st_mode | S_IWUSR) }
        }
    }
}
