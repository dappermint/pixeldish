import AppKit

struct SavedLookShuffle {
    var visited: Set<String>

    mutating func next(in ids: Set<String>, current: String?) -> String? {
        visited.formIntersection(ids)
        if visited == ids { visited.removeAll() }
        let remaining = ids.subtracting(visited)
        let other = remaining.filter { $0 != current }
        guard let next = other.randomElement() ?? remaining.randomElement() else { return nil }
        visited.insert(next)
        return next
    }
}

extension AppDelegate {
    @objc func shuffleDraft() {
        guard let model else { return }
        if let look = shuffled(model.draft, display: nil) {
            model.replaceDraft(look, action: "Shuffle Preview")
        } else {
            model.message = "Save another look to shuffle through Saved Looks."
        }
    }

    private func shuffled(_ look: WallpaperLook, display: String?) -> WallpaperLook? {
        if Pref.d.bool(forKey: "shuffleSavedOnly") {
            let saved = savedLooks()
            let current = look.photo == nil ? look.id : nil
            let ids = Set(saved.compactMap { $0["id"] as? String })
            let key = "savedShuffleVisited.\(display ?? "preview")"
            var cycle = SavedLookShuffle(visited: Set(Pref.d.stringArray(forKey: key) ?? []))
            let id = cycle.next(in: ids, current: current)
            if display != nil { Pref.d.set(cycle.visited.sorted(), forKey: key) }
            guard let id, id != current, let pattern = Config.resolve(id, saved) else { return nil }
            return WallpaperLook(pattern)
        }
        let shape = Int.random(in: kShapeNames.indices)
        var pattern = look.pattern
        pattern["name"] = nil
        pattern["shape"] = kShapeNames[shape]
        pattern["params"] = Dictionary(uniqueKeysWithValues: shapeParams(shape).map {
            ($0.key, Double.random(in: $0.range))
        })
        pattern["dither"] = kDitherNames.randomElement()
        pattern["palette"] = kPalettes.randomElement()?.0
        pattern["seed"] = timeSeed()
        return WallpaperLook(pattern)
    }

    func shuffleIfDue() {
        if Pref.d.bool(forKey: "autoShuffle"), Date().timeIntervalSince(lastShuffle) >= 3_600 {
            shuffleWallpapers(target: nil)
        }
    }

    @objc func shuffleWallpaper(_ sender: NSMenuItem) {
        shuffleWallpapers(target: sender.representedObject as? String)
    }

    private func shuffleWallpapers(target: String?) {
        lastShuffle = Date()
        let ids = assignments.shuffleTargets(displays.map(\.id), target: target)
        var changed = Set<String>()
        for id in ids {
            guard let current = assignments.look(for: id, main: mainID),
                  let next = shuffled(current, display: id)
            else { continue }
            do {
                try assignments.set(next, for: id, main: mainID)
                changed.insert(id)
            } catch {
                report(error.localizedDescription)
            }
        }
        if !changed.isEmpty { commitWallpapers(mainChanged: changed.contains(mainID)) }
    }

    @objc func previousWallpaper(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, assignments.canGoBack(id) else { return }
        assignments.previous(id)
        commitWallpapers(mainChanged: id == mainID)
    }
}
