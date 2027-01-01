import AppKit
import UniformTypeIdentifiers

extension AppDelegate {
    func mirrorMain() {
        guard let look = assignments.look(for: mainID, main: mainID) else {
            model?.message = "Set a wallpaper on the main display first."
            return
        }
        model?.stageMirror(look)
    }

    @objc func setWallpaper() {
        guard let model, displays.contains(where: { $0.id == model.selectedID }) else { return }
        let id = model.selectedID
        if model.mirrorOnApply, id == mainID || assignments.look(for: mainID, main: mainID) != model.draft {
            model.message = "The main display changed. Choose your display again."
            return
        }
        if !model.mirrorOnApply, assignments.look(for: id, main: mainID) == model.draft {
            model.message = "This wallpaper is already set."
            return
        }
        let look = model.mirrorOnApply ? nil : model.draft
        if let photo = look?.photo, NSImage(contentsOf: photo)?.isValid != true {
            model.message = "The photo is unavailable. Choose the file again."
            return
        }
        do {
            try assignments.set(look, for: id, main: mainID)
        } catch {
            model.message = "Couldn’t keep a copy of this photo. \(error.localizedDescription)"
            return
        }
        commitWallpapers(mainChanged: id == mainID)
        selectDisplay(id)
        model.message = lastError ?? "Wallpaper set."
    }

    func commitWallpapers(mainChanged: Bool) {
        lastError = nil
        status?.button?.toolTip = "Pixeldish"
        if mainChanged, let look = assignments.look(for: mainID, main: mainID), look.photo == nil {
            assignments.useGlobal(look, for: mainID)
            Config.setPattern(look.pattern)
            Config.save()
            if let error = Config.lastError { report(error) }
        }
        updateDisplays()
    }

    @objc func savePattern() { saveDraft(replacing: nil) }

    func saveDraft(replacing id: String?) {
        guard let model, model.draft.photo == nil else { return }
        let look = model.draft
        var saved = savedLooks()
        guard !saved.contains(where: { $0["id"] as? String == look.id }) else {
            model.message = "This pattern is already in your library."
            return
        }
        var pattern = withID(look.pattern)
        if let id {
            guard !Config.managedIDs.contains(id), let index = saved.firstIndex(where: { $0["id"] as? String == id })
            else { return }
            pattern["name"] = WallpaperLook(saved[index]).name
            saved[index] = pattern
        } else {
            if pattern["name"] == nil { pattern["name"] = "\(look.palette) \(look.shape)" }
            saved.insert(pattern, at: 0)
        }
        Config.save(library: saved)
        model.message = Config.lastError ?? (id == nil ? "Pattern saved." : "Pattern replaced.")
    }

    func deleteSaved(_ id: String) {
        guard !Config.managedIDs.contains(id) else { return }
        Config.save(library: savedLooks().filter { $0["id"] as? String != id })
        model?.message = Config.lastError
    }

    func renameSaved(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var saved = savedLooks()
        guard !name.isEmpty, !Config.managedIDs.contains(id),
              let index = saved.firstIndex(where: { $0["id"] as? String == id })
        else { return }
        saved[index]["name"] = name
        Config.save(library: saved)
        model?.message = Config.lastError
    }

    @objc func copyPattern() {
        guard let draft = model?.draft, draft.photo == nil else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(KYAML.emit(withID(draft.pattern), line: true), forType: .string)
    }

    @objc func pastePattern() {
        guard let s = NSPasteboard.general.string(forType: .string),
              let value = try? KYAML.parse(s.trimmingCharacters(in: .whitespacesAndNewlines)),
              let pattern = Config.resolve(value, savedLooks())
        else {
            model?.message = "Copy a Pixeldish pattern or a library pattern ID first."
            return
        }
        model?.replaceDraft(WallpaperLook(pattern), action: "Paste Pattern")
    }

    @objc func pickPhoto() { chooseImage(palette: false) }
    func pickPalettePhoto() { chooseImage(palette: true) }

    private func chooseImage(palette: Bool) {
        guard let editor, let model else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.beginSheetModal(for: editor) { result in
            guard result == .OK, let url = panel.url else { return }
            guard let image = NSImage(contentsOf: url),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else {
                model.message = "Couldn’t read this photo. Choose a different image."
                return
            }
            if palette {
                guard let colors = PhotoPalette.generate(from: cg) else {
                    model.message = "Couldn’t extract a palette from this photo."
                    return
                }
                model.set("custom", colors.map(hexString), label: "Palette")
            } else {
                model.replaceDraft(WallpaperLook(pattern: model.draft.pattern, photo: url), action: "Use Photo")
            }
        }
    }

    @objc func exportPNG() { exportStill(save: true) }

    func exportStill(save: Bool) {
        guard let editor, let model,
              let screen = NSScreen.screens.first(where: { $0.displayID == model.selectedID })
        else { return }
        let w = Int(screen.frame.width * screen.backingScaleFactor)
        let h = Int(screen.frame.height * screen.backingScaleFactor)
        let draft = model.draft
        let time = model.preview?.lastFrame?.misc.z ?? model.preview?.now ?? 0
        let uniforms = draft.uniforms(w: w, h: h, time: time)
        let frozen: RenderedStill?
        if draft.photo == nil, draft.shape == "Wake" || kParticleShapes.contains(Int(uniforms.look.x)) {
            guard let frame = model.preview?.captureSimulation(uniforms) else {
                model.message = "The simulation hasn’t drawn this pattern yet. Try again after the preview updates."
                return
            }
            frozen = frame
        } else {
            frozen = nil
        }
        let render = { (url: URL) in
            DispatchQueue.global(qos: .userInitiated).async {
                let ok = writeStill(uniforms, photo: draft.photo, to: url, frozen: frozen)
                DispatchQueue.main.async {
                    if !ok {
                        model.message = "Couldn’t export this frame. Check the source and destination."
                    } else if !save {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        if save {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "Pixeldish.png"
            panel.beginSheetModal(for: editor) { result in
                if result == .OK, let url = panel.url { render(url) }
            }
        } else {
            render(FileManager.default.temporaryDirectory.appending(path: "pixeldish-still.png"))
        }
    }
}

func writeStill(_ uniforms: Uniforms, photo: URL?, to url: URL, frozen: RenderedStill? = nil) -> Bool {
    let w = Int(uniforms.view.x), h = Int(uniforms.view.y)
    let bytes: [UInt8]?
    if let frozen {
        guard frozen.texture.width == w, frozen.texture.height == h else { return false }
        bytes = frozen.pixels()
    } else {
        guard w > 0, h > 0, let renderer = DishRenderer(shader: kShaderPath) else { return false }
        if let photo, !renderer.loadPhoto(photo) { return false }
        bytes = renderer.render(uniforms, w: w, h: h)
    }
    guard let pixels = bytes, let image = cgImage(pixels, w: w, h: h) else { return false }
    return writePNG(image, to: url)
}
