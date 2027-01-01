import Foundation

func draftChecks() -> [(String, Bool)] {
    let model = EditorModel()
    let start = WallpaperLook(pattern: ["shape": "Kerr", "params": ["inclination": 24]])
    let before = patternID(currentPattern()), custom = PhotoPalette.stored()
    model.load(start, displayID: "main")
    model.editingSlider(true, label: "Contrast")
    model.set("contrast", 1.2, label: "Contrast")
    model.set("contrast", 1.4, label: "Contrast")
    model.editingSlider(false, label: "Contrast")
    let edited = model.draft
    model.undoManager.undo()
    let reversed = model.draft == start && !model.isDirty && !model.undoManager.canUndo
    model.undoManager.redo()
    let redone = model.draft == edited && model.isDirty
    model.set("shape", "Binary", label: "Shape")
    let inclination = (model.draft.pattern["params"] as? [String: Double])?["inclination"]
    let colors = ["#001122", "#334455", "#667788", "#99aabb", "#ddeeff"]
    model.set("custom", colors, label: "Palette")
    model.set("palette", "Nord", label: "Palette")
    model.set("palette", "Custom", label: "Palette")
    let restored = model.colors.map(hexString) == colors
    let photo = URL(fileURLWithPath: "/tmp/preview-only.png")
    model.load(WallpaperLook(pattern: [:], photo: photo), displayID: "second")
    let cleared = !model.isDirty && !model.undoManager.canUndo && !model.undoManager.canRedo
    model.set("invert", true, label: "Invert")
    return mirrorDraftChecks() + newPatternChecks() + disconnectChecks() + scheduleChecks() + crustDraftChecks() + [
        ("one undo reverses a whole slider drag", reversed && redone),
        ("changing shapes clears previous shape parameters", inclination == 75),
        ("custom colours survive switching between palettes", restored),
        ("loading a display clears draft history", cleared && model.selectedID == "second"),
        ("tuning a photo retains its source", model.draft.photo == photo && model.isDirty),
        (
            "draft edits leave wallpaper settings untouched",
            patternID(currentPattern()) == before &&
                PhotoPalette.stored() == custom
        )
    ]
}

private func mirrorDraftChecks() -> [(String, Bool)] {
    let model = EditorModel()
    let look = WallpaperLook(pattern: ["shape": "Echo"])
    model.load(look, displayID: "secondary")
    model.stageMirror(look)
    let staged = model.mirrorOnApply && model.isDirty
    model.undoManager.undo()
    let undone = !model.mirrorOnApply && !model.isDirty
    model.undoManager.redo()
    model.editingSlider(true, label: "Zoom")
    model.set("zoom", 1.2, label: "Zoom")
    model.editingSlider(false, label: "Zoom")
    let customized = !model.mirrorOnApply && model.isDirty
    model.undoManager.undo()
    let restored = model.mirrorOnApply && model.draft == look
    model.load(look, displayID: "main")
    return [
        ("mirroring is undoable even with identical looks", staged && undone),
        ("custom edits undo back to staged mirroring", customized && restored),
        ("changing displays clears staged mirroring", !model.mirrorOnApply && !model.isDirty)
    ]
}

private func newPatternChecks() -> [(String, Bool)] {
    let model = EditorModel()
    let photo = WallpaperLook(pattern: ["name": "Example", "invert": true], photo: URL(fileURLWithPath: "/tmp/example"))
    let target = WallpaperLook(["shape": "Drift"])
    model.load(photo, displayID: "main")
    model.newPattern("Echo")
    let fresh = model.draft
    let valid = fresh.shape == "Echo" && fresh.photo == nil && fresh.pattern["name"] == nil
        && fresh.pattern["invert"] as? Bool == false && model.isDirty
    model.undoManager.undo()
    let restored = model.draft == photo && !model.isDirty
    model.undoManager.redo()
    model.load(target, displayID: "second", keepingPreview: true)
    let carried = model.draft == fresh && model.selectedID == "second" && model.isDirty
    model.undoManager.undo()
    let undone = model.draft == target && !model.isDirty && !model.undoManager.canUndo
    model.stageMirror(photo)
    model.load(target, displayID: "main", keepingPreview: true)
    return [
        ("new pattern uses generator defaults and drops the photo", valid),
        ("undoing a new pattern recovers the previous draft", restored),
        ("keeping a preview moves it to the chosen display", carried),
        ("undo after switching restores the destination wallpaper", undone),
        (
            "carrying a preview keeps the photo but does not transfer a mirror link",
            model.draft == photo && !model.mirrorOnApply
        )
    ]
}

private func disconnectChecks() -> [(String, Bool)] {
    let app = AppDelegate(), model = EditorModel()
    let main = DisplayChoice(id: UUID().uuidString, name: "Main", aspect: 1.5)
    let target = WallpaperLook(["shape": "Wake"])
    app.model = model
    app.assignments.fallback = target
    model.load(WallpaperLook(["shape": "Echo"]), displayID: "other")
    model.set("contrast", 1.4, label: "Contrast")
    let edit = model.draft

    // A display change can report no screens before delivering the new main display.
    app.refreshEditorDisplays()
    app.displays = [main]
    app.refreshEditorDisplays()
    let kept = model.selectedID == main.id && model.draft == edit && model.isDirty
    model.undoManager.undo()
    return [
        ("disconnect keeps a dirty draft on the remaining display", kept),
        ("undo after disconnect restores the remaining wallpaper", model.draft == target && !model.isDirty)
    ]
}

private func crustDraftChecks() -> [(String, Bool)] {
    let defaults = WallpaperLook(["shape": "Crust"]).thumbnailUniforms().shp
    let choices = (kShapeParams["Crust"] ?? []).filter { $0.choices != nil }
    let valid = CrustSample.allCases.allSatisfy { sample in
        (0 ... 2).allSatisfy { field in
            let params = ["sample": sample.rawValue, "depth": 0, "field": field]
            let look = WallpaperLook(["shape": "Crust", "params": params])
            guard let saved = try? KYAML.parse(KYAML.emit(look.pattern)) as? [String: Any],
                  patternProblems(saved).isEmpty
            else { return false }
            let restored = WallpaperLook(saved)
            let knobs = restored.thumbnailUniforms().shp
            return look == restored && knobs.0.x == Float(sample.rawValue)
                && knobs.0.w == 0 && knobs.1.x == Float(field)
        }
    }
    let discrete = choices.allSatisfy { p in
        let value = p.randomValue()
        let fractional: [String: Any] = ["shape": "Crust", "params": [p.key: 0.6]]
        let canonical = normalizePattern(fractional)["params"] as? [String: Double]
        return p.range.contains(value) && value == value.rounded() && canonical?[p.key] == 1 &&
            !patternProblems(fractional).isEmpty &&
            !patternProblems(["shape": "Crust", "params": [p.key: p.range.upperBound + 1]]).isEmpty
    }
    return [
        ("Crust defaults to the total density", defaults.0 == SIMD4(1, 61, 22, 18) && defaults.1.x == 0),
        ("Crust samples and density fields round-trip through KYAML", valid),
        ("Crust picks whole indices and rejects invalid choices", choices.count == 2 && discrete)
    ]
}

private func scheduleChecks() -> [(String, Bool)] {
    let photo = WallpaperLook(pattern: [:], photo: URL(fileURLWithPath: "/tmp/example"))
    let still = WallpaperLook(["shape": "Pipes", "params": ["speed": 0]])
    let simulation = kShapeNames.firstIndex(of: "Wake") ?? 0
    let hidden = WallpaperSchedule(live: true, animates: true, visible: false, hyper: false, shape: simulation)
    let stopped = WallpaperSchedule(live: false, animates: true, visible: true, hyper: false, shape: simulation)
    let visible = WallpaperSchedule(live: true, animates: true, visible: true, hyper: false, shape: simulation)
    let hyper = WallpaperSchedule(live: true, animates: true, visible: true, hyper: true, shape: simulation)
    let field = WallpaperSchedule(live: true, animates: true, visible: true, hyper: false, shape: 0)
    return [
        (
            "photos and stationary pipes stay still",
            !photo.animates && !still.animates
                && WallpaperLook(["shape": "Pipes"]).animates
        ),
        (
            "warp is hidden only for photos and generators bypassing it",
            !photo.supportsWarp &&
                kShapeNames.filter { !WallpaperLook(["shape": $0]).supportsWarp } == [
                    "Pipes",
                    "Protodisk",
                    "Magnetar",
                    "Wake",
                    "Crust"
                ]
        ),
        (
            "covered clocks stay linked without polling",
            hidden.running && !hidden.sampleCoverage
                && hidden.interval(fps: 20) == nil
        ),
        (
            "paused wallpapers stop clocks and polling",
            !stopped.running && !stopped.sampleCoverage
                && stopped.interval(fps: 20) == nil
        ),
        (
            "visible simulations sample coverage twice a second",
            visible.sampleCoverage && visible.interval(fps: 60) == 0.5
        ),
        (
            "maximum refresh uses only the display link",
            hyper.draw && !hyper.sampleCoverage && hyper.interval(fps: 120) == nil
        ),
        ("fields draw at 20 Hz without sampling coverage", !field.sampleCoverage && field.interval(fps: 20) == 0.05)
    ]
}
