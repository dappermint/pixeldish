import AppKit

extension AppDelegate: NSMenuDelegate, NSMenuItemValidation {
    func buildMenus() {
        let bar = NSMenu()
        let app = bar.section("Pixeldish")
        app.addItem(
            withTitle: "About Pixeldish",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        app.addItem(.separator())
        app.command("Settings…", #selector(openSettings), ",", self)
        app.addItem(.separator())
        NSApp.servicesMenu = app.section("Services")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Pixeldish", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        .keyEquivalentModifierMask = [.command, .option]
        app.addItem(
            withTitle: "Show All",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Pixeldish", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        editorCommands(bar)
        let window = bar.section("Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.command("Show Pixeldish", #selector(openEditor), "0", self)
        window.command("Displays…", #selector(chooseDisplay), "D", self)
        NSApp.windowsMenu = window
        NSApp.mainMenu = bar
    }

    func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = dishIcon()
        item.button?.setAccessibilityLabel("Pixeldish")
        item.button?.toolTip = "Pixeldish"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        status = item
    }

    @objc func choosePattern() {
        openEditor()
        model?.choosingPattern = true
    }

    @objc func chooseDisplay() {
        openEditor()
        model?.choosingDisplay = true
    }

    private func editorCommands(_ bar: NSMenu) {
        let file = bar.section("File")
        file.command("New Pattern…", #selector(choosePattern), "n", self)
        file.command("Open Photo…", #selector(pickPhoto), "o", self)
        file.command("Save Pattern", #selector(savePattern), "s", self)
        file.command("Export PNG…", #selector(exportPNG), "e", self)
        file.addItem(.separator())
        file.command("Set Wallpaper", #selector(setWallpaper), "\r", self)
        file.command("Revert to Wallpaper", #selector(revertDraft), "", self)
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = bar.section("Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.command("Copy Pattern", #selector(copyPattern), "C", self)
        edit.command("Paste Pattern", #selector(pastePattern), "V", self)
        edit.command("Shuffle Preview", #selector(shuffleDraft), "r", self)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(choosePattern), #selector(chooseDisplay):
            return editor?.attachedSheet == nil
        case #selector(openSettings), #selector(openEditor), #selector(toggleAnimation),
             #selector(shuffleWallpaper(_:)), #selector(previousWallpaper(_:)): return true
        default:
            guard let editor, editor.isKeyWindow, let model else { return false }
            if menuItem.action == #selector(savePattern) || menuItem.action == #selector(copyPattern) {
                return model.draft.photo == nil
            }
            return !model.selectedID.isEmpty
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        menu.command("Open Pixeldish", #selector(openEditor), "", self)
        let available = editor?.attachedSheet == nil
        menu.command("New Pattern…", #selector(choosePattern), "", self).isEnabled = available
        menu.command("Displays…", #selector(chooseDisplay), "", self).isEnabled = available
        menu.addItem(.separator())
        let title = Pref.d.bool(forKey: "animate") ? "Pause Animation" : "Resume Animation"
        menu.command(title, #selector(toggleAnimation), "", self)
        displayMenu(menu, title: "Shuffle", action: #selector(shuffleWallpaper(_:)), all: true)
        displayMenu(menu, title: "Previous Wallpaper", action: #selector(previousWallpaper(_:)), all: false)
        menu.addItem(.separator())
        menu.command("Settings…", #selector(openSettings), ",", self)
        menu.addItem(withTitle: "Quit Pixeldish", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            .target = NSApp
    }

    private func displayMenu(_ menu: NSMenu, title: String, action: Selector, all: Bool) {
        let list = displays.count > 1 ? menu.section(title) : menu
        list.autoenablesItems = false
        for screen in displays {
            let label = list === menu ? title : screen.name
            let item = list.command(label, action, "", self)
            item.representedObject = screen.id
            item.isEnabled = all ? assignments.look(for: screen.id, main: mainID) != nil
                : assignments.canGoBack(screen.id)
        }
        if all, list !== menu {
            list.addItem(.separator())
            list.command("All Displays", action, "", self).isEnabled =
                !assignments.shuffleTargets(displays.map(\.id), target: nil).isEmpty
        }
    }

    @objc private func toggleAnimation() {
        Pref.d.set(!Pref.d.bool(forKey: "animate"), forKey: "animate")
        Config.save()
    }
}

private extension NSMenu {
    func section(_ title: String) -> NSMenu {
        let child = NSMenu(title: title)
        addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = child
        return child
    }

    @discardableResult
    func command(_ title: String, _ action: Selector, _ key: String, _ target: AnyObject) -> NSMenuItem {
        let item = addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = target
        return item
    }
}
