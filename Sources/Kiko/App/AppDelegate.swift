import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var pet: Pet!
    private var status: NSStatusItem!
    private var statsWindow: StatsWindow?
    private var welcomeWindow: WelcomeWindow?
    private var homeWindow: HomeWindow?
    private let sizes: [(String, CGFloat)] = [("Extra Small", 70), ("Small", 95), ("Medium", 130), ("Large", 170)]

    func applicationDidFinishLaunching(_ notification: Notification) {
        AgentInbox.prepare()
        let saved = UserDefaults.standard.double(forKey: "kiko.size")
        pet = Pet(unit: saved > 0 ? CGFloat(saved) : 130)
        pet.wander = UserDefaults.standard.object(forKey: "kiko.wander") as? Bool ?? true
        pet.stayIdle = UserDefaults.standard.object(forKey: "kiko.stayIdle") as? Bool ?? false
        pet.windowAdventures = UserDefaults.standard.object(forKey: "kiko.windows") as? Bool ?? true
        pet.festivals = UserDefaults.standard.object(forKey: "kiko.festivals") as? Bool ?? true
        pet.musicDances = UserDefaults.standard.object(forKey: "kiko.music") as? Bool ?? true
        pet.snowEnabled = UserDefaults.standard.object(forKey: "kiko.snow") as? Bool ?? false
        pet.notchLounge = UserDefaults.standard.object(forKey: "kiko.notch") as? Bool ?? true
        pet.callBehavior = CallBehavior(rawValue: UserDefaults.standard.string(forKey: "kiko.calls") ?? "") ?? .quiet
        pet.start()

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "leaf", accessibilityDescription: "Kiko")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu

        // right-click (or ctrl-click) on Kiko opens the same menu
        pet.view.onRightClick = { [weak self] event in
            guard let self = self else { return }
            let m = NSMenu()
            self.fill(m)
            NSMenu.popUpContextMenu(m, with: event, for: self.pet.view)
        }

        if WelcomeWindow.shouldShowOnLaunch {
            showWelcome()
        }
    }

    func applicationWillTerminate(_ notification: Notification) { pet.stop() }

    func menuNeedsUpdate(_ menu: NSMenu) { fill(menu) }

    // MARK: building the menu

    /// Fills a menu with everything Kiko can do. Used for the menu bar and for right-clicking Kiko.
    private func fill(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        let s = pet.stats
        let header = NSMenuItem(title: "Kiko", action: nil, keyEquivalent: "")
        header.attributedTitle = NSAttributedString(string: "Kiko  🎋  \(moodWord)", attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(info("full    \(dots(100 - s.hunger))"))
        menu.addItem(info("joy     \(dots(s.joy))"))
        menu.addItem(info("energy  \(dots(s.energy))\(powerNote)"))
        menu.addItem(item("Kiko's day…", "chart.bar.fill", #selector(showStats), "s"))
        menu.addItem(item("Welcome guide 🎋", "sparkles", #selector(showWelcome), ""))
        menu.addItem(item("Kiko Home…", "house.fill", #selector(showHome), "h"))
        menu.addItem(.separator())

        if pet.isHidden {
            menu.addItem(item("Show Kiko", "pawprint.fill", #selector(showKiko), "k"))
            menu.addItem(item("Kiko's day…", "chart.bar.fill", #selector(showStats), "s"))
            addReminderItems(menu)
            menu.addItem(.separator())
            menu.addItem(item("Quit Kiko", "power", #selector(quit), "q"))
            return
        }

        menu.addItem(item(pet.tooTired ? "Feed bamboo  ← Kiko needs energy!" : "Feed bamboo", "leaf.fill", #selector(feed), "f"))
        menu.addItem(item("Give an apple 🍎", "fork.knife", #selector(apple), ""))
        menu.addItem(item("Climb the bamboo", "arrow.up.to.line", #selector(climb), ""))
        menu.addItem(item("Nap time", "moon.zzz.fill", #selector(nap), "n"))
        menu.addItem(item("Wave hello", "hand.wave.fill", #selector(wave), ""))
        menu.addItem(item("Dance 🎶", "music.note", #selector(dance), ""))
        menu.addItem(item("Come here", "figure.walk", #selector(comeHere), "c"))
        let idleHere = item("Idle here 🎋", "hand.raised.fill", #selector(toggleStayIdle), "")
        idleHere.state = pet.stayIdle ? .on : .off
        idleHere.toolTip = "She stays where she is (or where you drop her) and just sits reacting — turn off to let her roam again."
        menu.addItem(idleHere)

        let games = NSMenuItem(title: "Play a game", action: nil, keyEquivalent: "")
        games.image = symbol("gamecontroller.fill")
        let gm = NSMenu()
        gm.addItem(item("Catch the falling leaves 🍃", "hand.tap.fill", #selector(leafGame), ""))
        gm.addItem(item("Hide and seek 🙈", "eye.fill", #selector(hideSeek), ""))
        gm.addItem(item("Tug of war 💪", "hand.raised.fill", #selector(tugGame), ""))
        let laser = item("Laser pointer toy 🔴", "circle.fill", #selector(toggleLaser), "")
        laser.state = pet.laserRunning ? .on : .off
        gm.addItem(laser)
        let butterfly = item("Butterfly flutter 🦋", "bird.fill", #selector(toggleButterfly), "")
        butterfly.state = pet.butterflyRunning ? .on : .off
        gm.addItem(butterfly)
        games.submenu = gm
        menu.addItem(games)
        menu.addItem(.separator())

        addReminderItems(menu)
        menu.addItem(.separator())

        menu.addItem(item("Tell me a red panda fact", "lightbulb.fill", #selector(fact), ""))
        menu.addItem(item("Help real red pandas 🧡", "heart.fill", #selector(help), ""))
        menu.addItem(.separator())

        menu.addItem(item("Hide Kiko", "eye.slash.fill", #selector(hideKiko), "k"))
        menu.addItem(item("Hide for 1 hour", "clock.fill", #selector(hideHour), ""))

        // Important settings live on the outer menu, one click away.
        menu.addItem(.separator())
        let snow = item("Snow effects ❄️", "snowflake", #selector(toggleSnow), "")
        snow.state = pet.snowEnabled ? .on : .off
        snow.toolTip = "Off by default: no snow in winter or from real weather. Turn on to bring back snowfall."
        menu.addItem(snow)
        let focusTitle: String = {
            let s = Int(ceil(pet.notch.focusRemaining))
            let clock = String(format: "%d:%02d", s / 60, s % 60)
            if pet.notch.isFocusRunning { return "Focus \(clock) — tap to pause 🎋" }
            if pet.notch.focusRemaining < pet.notch.focusTotalSeconds - 0.5 { return "Focus paused \(clock) — tap to resume" }
            return "Start 25-min focus 🎋"
        }()
        let focus = item(focusTitle, "timer", #selector(toggleFocus), "")
        focus.state = pet.notch.isFocusRunning ? .on : .off
        menu.addItem(focus)
        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        sizeItem.image = symbol("textformat.size")
        let sizeMenu = NSMenu()
        for (i, (name, value)) in sizes.enumerated() {
            let it = item(name, nil, #selector(setSize(_:)), "")
            it.tag = i
            it.state = abs(pet.unit - value) < 1 ? .on : .off
            sizeMenu.addItem(it)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        let paceItem = NSMenuItem(title: "Animation pace", action: nil, keyEquivalent: "")
        paceItem.image = symbol("tortoise.fill")
        let paceMenu = NSMenu()
        for (i, (name, value)) in KikoPace.values.enumerated() {
            let it = item(name, nil, #selector(setPace(_:)), "")
            it.tag = i
            it.state = abs(KikoPace.multiplier - value) < 0.05 ? .on : .off
            paceMenu.addItem(it)
        }
        paceItem.submenu = paceMenu
        menu.addItem(paceItem)
        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        settings.image = symbol("gearshape.fill")
        let sm = NSMenu()
        let wander = item("Wander around on her own", "pawprint.fill", #selector(toggleWander), "")
        wander.state = pet.wander ? .on : .off
        sm.addItem(wander)
        let windows = item("Climb on my windows", "macwindow", #selector(toggleWindows), "")
        windows.state = pet.windowAdventures ? .on : .off
        sm.addItem(windows)
        let fest = item("Festive effects (Christmas, New Year…)", "sparkles", #selector(toggleFestivals), "")
        fest.state = pet.festivals ? .on : .off
        sm.addItem(fest)
        let music = item("Dance when music plays 🎵", "music.note", #selector(toggleMusic), "")
        music.state = pet.musicDances ? .on : .off
        sm.addItem(music)
        let notch = item("Wait in the notch when fullscreen", "menubar.rectangle", #selector(toggleNotch), "")
        notch.state = pet.notchLounge ? .on : .off
        notch.toolTip = "A miniature Kiko waits in a small black island at the top of the screen, plays, hides and shows alerts there. Click the island to open her bigger card with stats, and feed her an apple or bamboo."
        sm.addItem(notch)
        let calls = NSMenuItem(title: "During calls (mic/camera)", action: nil, keyEquivalent: "")
        calls.image = symbol("video.fill")
        let cm = NSMenu()
        for b in CallBehavior.allCases {
            let it = item(b.title, nil, #selector(setCallBehavior(_:)), "")
            it.representedObject = b.rawValue
            it.state = pet.callBehavior == b ? .on : .off
            it.toolTip = b.hint
            cm.addItem(it)
        }
        calls.submenu = cm
        sm.addItem(calls)
        let cityTitle = pet.weather.city.map { "Weather city: \($0)…" } ?? "Set my city for weather…"
        sm.addItem(item(cityTitle, "cloud.sun.fill", #selector(setCity), ""))
        sm.addItem(.separator())
        sm.addItem(item("Agent alerts: send a test", "bolt.fill", #selector(testAlert), ""))
        sm.addItem(item("Agent alerts: copy Claude Code hooks", "doc.on.clipboard", #selector(copyHooks), ""))
        sm.addItem(item("Agent alerts: open inbox folder", "folder", #selector(openInbox), ""))
        settings.submenu = sm
        menu.addItem(settings)

        menu.addItem(testLab())

        menu.addItem(.separator())
        menu.addItem(item("Quit Kiko", "power", #selector(quit), "q"))
    }

    /// 🧪 Every behaviour on demand, plus pretend battery, weather and festivals.
    private func testLab() -> NSMenuItem {
        let lab = NSMenuItem(title: "🧪 Test lab", action: nil, keyEquivalent: "")
        lab.image = symbol("flask.fill")
        let m = NSMenu()
        m.autoenablesItems = false
        func section(_ title: String, _ items: [(String, String)]) {
            let head = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            head.attributedTitle = NSAttributedString(string: title, attributes: [.font: NSFont.boldSystemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
            head.isEnabled = false
            m.addItem(head)
            for (name, id) in items {
                let it = item("   " + name, nil, #selector(runTest(_:)), "")
                it.representedObject = id
                m.addItem(it)
            }
        }
        section("ON A WINDOW", [("Hop onto a window", "win.hop"), ("Peek over the edge", "win.peek"), ("Sit with legs dangling", "win.dangle"),
                                ("Lie on the edge", "win.lie"), ("Slip and hang from the edge", "win.hang"),
                                ("Jump to another window", "win.jump"), ("Jump down to the bottom", "win.down")])
        section("BAMBOO", [("Climb and nap on the branch", "bamboo.nap"), ("Climb and slide down", "bamboo.view")])
        section("FOOD", [("Drop an apple", "food.apple"), ("Drop bamboo", "food.bamboo")])
        section("LITTLE MOMENTS", [("Chase her tail", "play.tail"), ("Roll over", "play.roll"), ("Yawn", "play.yawn"),
                                   ("Scratch her ear", "play.scratch"), ("Look around", "play.look"), ("Stretch", "play.stretch"),
                                   ("Purr", "play.purr"), ("Peek from the screen edge", "play.edge"),
                                   ("Throw her like a ball", "play.ball")])
        section("REACTIONS", [("Sneeze 🤧", "reaction.sneeze"), ("Shock 😮", "reaction.shock"),
                              ("Laugh 😆", "reaction.laugh"), ("Grumpy 😤", "reaction.grumpy"),
                              ("Sleepy 😴", "reaction.sleepy"), ("Typing ⌨️ (simulated)", "typing.demo")])
        section("GAMES", [("Hide and seek", "game.hide"), ("Catch the leaves", "game.leaves"), ("Tug of war", "game.tug")])
        section("MUSIC & CALLS", [("Dance to music", "media.dance"), ("Stop dancing", "media.dance.stop"),
                                   ("A call starts", "call.on"), ("A call ends", "call.off")])
        section("LASER POINTER", [("Start the laser toy", "laser.start"), ("Stop the laser toy", "laser.stop")])
        section("BUTTERFLY", [("Release a butterfly", "butterfly.start"), ("Shoo the butterfly away", "butterfly.stop")])
        section("FULLSCREEN NOTCH", [("Peek from the notch", "notch.show"), ("Fold the notch away", "notch.hide"),
                                     ("Hide and seek in the notch", "notch.seek"), ("Nibble a snack in the notch", "notch.snack"),
                                     ("Hop in the notch", "notch.hop"), ("Wake up in the notch", "notch.wake"),
                                     ("Show a message in the notch", "notch.message")])
        section("KIKO'S DAY", [("Open the stats card", "stats.show")])
        section("PRETEND BATTERY / ENERGY", [("Charging", "look.charged"), ("Low battery", "look.low"), ("Real battery", "look.real"),
                                             ("Out of energy (feed me)", "energy.empty"), ("Full energy", "energy.full")])
        section("PRETEND WEATHER", [("Rain", "sky.rain"), ("Snow", "sky.snow"), ("Storm", "sky.storm"), ("Clear", "sky.clear"), ("Real weather", "sky.real")])
        section("PRETEND FESTIVAL", [("Christmas", "fest.christmas"), ("New Year", "fest.newyear"), ("Thanksgiving", "fest.thanks"),
                                     ("Red Panda Day", "fest.redpanda"), ("Real date", "fest.real")])
        section("LIFE", [("Fall asleep and wake (away mode)", "life.sleep"), ("Say today's greeting again", "life.greet"),
                         ("Show welcome guide", "welcome.show"),
                         ("Goodbye walk, back in 15 s", "life.bye"), ("Reminder in 10 seconds", "life.reminder"),
                         ("Agent alert: done", "life.done"), ("Agent alert: needs you", "life.needs")])
        lab.submenu = m
        return lab
    }

    @objc private func runTest(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if id == "stats.show" { showStats(); return }
        if id == "welcome.show" { showWelcome(); return }
        pet.test(id)
    }

    private func addReminderItems(_ menu: NSMenu) {
        menu.addItem(item("Remind me…", "alarm.fill", #selector(remindMe), "r"))
        let upcoming = Reminders.all
        if !upcoming.isEmpty {
            let f = DateFormatter()
            f.timeStyle = .short
            f.dateStyle = Calendar.current.isDateInToday(upcoming.last!.due) ? .none : .short
            let parent = NSMenuItem(title: "Upcoming reminders (\(upcoming.count))", action: nil, keyEquivalent: "")
            parent.image = symbol("list.bullet")
            let sub = NSMenu()
            for r in upcoming {
                let it = item("\(f.string(from: r.due)) · \(r.text)  — cancel", "xmark.circle", #selector(cancelReminder(_:)), "")
                it.representedObject = r.id.uuidString
                sub.addItem(it)
            }
            parent.submenu = sub
            menu.addItem(parent)
        }
    }

    private var moodWord: String {
        let s = pet.stats
        if pet.tooTired { return "out of energy — feed me 🎋" }
        if pet.meeting { return "quiet — you're on a call 🤫" }
        if pet.mode == .dance { return "dancing 🎶" }
        if pet.laserRunning { return "chasing the laser 🔴" }
        if pet.butterflyRunning { return "chasing a butterfly 🦋" }
        if pet.mode == .sleep || pet.mode == .branch { return "sleeping" }
        if pet.look == .charged { return "charged up ⚡" }
        if pet.look == .low { return "low battery 🪫" }
        if s.hunger > 80 { return "hungry" }
        if s.energy < 25 { return "sleepy" }
        if s.joy > 75 { return "happy" }
        return "curious"
    }

    private var powerNote: String {
        let p = pet.power
        guard p.hasBattery else { return "" }
        return p.charging ? "  ⚡\(p.percent)%" : "  🔋\(p.percent)%"
    }

    private func dots(_ v: Double) -> String {
        let n = Int((v / 20).rounded())
        return String(repeating: "●", count: n) + String(repeating: "○", count: 5 - n)
    }

    private func info(_ t: String) -> NSMenuItem {
        let it = NSMenuItem(title: t, action: nil, keyEquivalent: "")
        it.attributedTitle = NSAttributedString(string: t, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                                                                        .foregroundColor: NSColor.secondaryLabelColor])
        it.isEnabled = false
        return it
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private func item(_ title: String, _ icon: String?, _ action: Selector, _ key: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        it.isEnabled = true
        if let icon = icon { it.image = symbol(icon) }
        return it
    }

    // MARK: actions

    @objc private func noop() {}
    @objc private func feed() { pet.feed() }
    @objc private func apple() { pet.apple() }
    @objc private func climb() { pet.climbBamboo(fast: true) }
    @objc private func nap() { pet.nap() }
    @objc private func wave() { pet.wave() }
    @objc private func dance() { pet.dance() }
    @objc private func comeHere() { pet.comeHere() }
    @objc private func fact() { pet.fact() }
    @objc private func help() { NSWorkspace.shared.open(Facts.helpURL) }
    @objc private func leafGame() { pet.startLeafGame() }
    @objc private func hideSeek() { pet.startHideAndSeek() }
    @objc private func tugGame() { pet.startTug() }
    @objc private func toggleLaser() { pet.toggleLaser() }
    @objc private func toggleButterfly() { pet.toggleButterfly() }
    @objc private func hideKiko() { pet.hide() }
    @objc private func hideHour() { pet.hide(for: 60) }
    @objc private func showKiko() { pet.show() }

    @objc private func showWelcome() {
        if welcomeWindow == nil {
            welcomeWindow = WelcomeWindow(pet: pet) { [weak self] in
                self?.showHome()
            }
        }
        welcomeWindow?.present()
    }

    @objc private func showHome() {
        if homeWindow == nil {
            homeWindow = HomeWindow(pet: pet) { [weak self] in
                self?.showStats()
            }
        }
        homeWindow?.present()
    }

    @objc private func showStats() {
        pet.refreshStatsDay()
        if statsWindow == nil {
            statsWindow = StatsWindow { [weak self] in self?.pet.stats ?? Stats() }
        }
        statsWindow?.present()
    }

    @objc private func toggleWindows() {
        pet.windowAdventures.toggle()
        UserDefaults.standard.set(pet.windowAdventures, forKey: "kiko.windows")
        if !pet.windowAdventures { pet.comeHere() }
    }

    @objc private func toggleFestivals() {
        pet.festivals.toggle()
        UserDefaults.standard.set(pet.festivals, forKey: "kiko.festivals")
    }

    @objc private func toggleMusic() {
        pet.musicDances.toggle()
        UserDefaults.standard.set(pet.musicDances, forKey: "kiko.music")
    }

    @objc private func toggleSnow() {
        pet.snowEnabled.toggle()
        UserDefaults.standard.set(pet.snowEnabled, forKey: "kiko.snow")
    }

    @objc private func toggleFocus() { pet.notch.toggleFocus() }

    @objc private func toggleNotch() {
        pet.notchLounge.toggle()
        UserDefaults.standard.set(pet.notchLounge, forKey: "kiko.notch")
    }

    @objc private func setCallBehavior(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let behavior = CallBehavior(rawValue: raw) else { return }
        pet.callBehavior = behavior
        UserDefaults.standard.set(behavior.rawValue, forKey: "kiko.calls")
    }

    @objc private func toggleWander() {
        pet.wander.toggle()
        UserDefaults.standard.set(pet.wander, forKey: "kiko.wander")
    }

    @objc private func toggleStayIdle() {
        pet.stayIdle.toggle()
        UserDefaults.standard.set(pet.stayIdle, forKey: "kiko.stayIdle")
    }

    @objc private func setSize(_ sender: NSMenuItem) {
        let v = sizes[sender.tag].1
        pet.setSize(v)
        UserDefaults.standard.set(Double(v), forKey: "kiko.size")
    }

    @objc private func setPace(_ sender: NSMenuItem) {
        KikoPace.set(KikoPace.values[sender.tag].1)
    }

    @objc private func testAlert() { pet.alert(kind: "done", message: "this is a test alert 🎋") }

    @objc private func copyHooks() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(AgentInbox.claudeHooks, forType: .string)
        pet.alert(kind: "done", message: "hooks copied! paste them into ~/.claude/settings.json")
    }

    @objc private func openInbox() { NSWorkspace.shared.open(AgentInbox.folder) }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: reminders

    private let reminderChoices: [(String, Double)] = [("in 5 minutes", 5), ("in 10 minutes", 10), ("in 15 minutes", 15), ("in 30 minutes", 30),
                                                       ("in 45 minutes", 45), ("in 1 hour", 60), ("in 2 hours", 120), ("at a time…", -1)]

    @objc private func remindMe() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "What should Kiko remind you about?"
        alert.informativeText = "Kiko will run over and tell you."
        alert.addButton(withTitle: "Remind me")
        alert.addButton(withTitle: "Cancel")

        let box = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 84))
        let text = NSTextField(frame: NSRect(x: 0, y: 56, width: 280, height: 24))
        text.placeholderString = "drink water, call mum, stand up…"
        let when = NSPopUpButton(frame: NSRect(x: 0, y: 26, width: 160, height: 26), pullsDown: false)
        when.addItems(withTitles: reminderChoices.map { $0.0 })
        when.selectItem(at: 3)
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        picker.datePickerElements = [.hourMinute]
        picker.datePickerStyle = .textFieldAndStepper
        picker.dateValue = Date().addingTimeInterval(3600)
        box.addSubview(text); box.addSubview(when); box.addSubview(picker)
        alert.accessoryView = box
        alert.window.initialFirstResponder = text

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let what = text.stringValue.trimmingCharacters(in: .whitespaces)
        let label = what.isEmpty ? "time's up!" : what
        let choice = reminderChoices[max(0, when.indexOfSelectedItem)]
        if choice.1 > 0 {
            Reminders.add(label, in: choice.1)
        } else {
            // a clock time today (or tomorrow if it has passed)
            let cal = Calendar.current
            let hm = cal.dateComponents([.hour, .minute], from: picker.dateValue)
            var due = cal.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: Date()) ?? Date()
            if due <= Date() { due = cal.date(byAdding: .day, value: 1, to: due) ?? due }
            Reminders.add(label, at: due)
        }
        pet.wave()
    }

    @objc private func cancelReminder(_ sender: NSMenuItem) {
        if let s = sender.representedObject as? String, let id = UUID(uuidString: s) { Reminders.cancel(id) }
    }

    // MARK: weather city

    @objc private func setCity() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Which city's weather should Kiko feel?"
        alert.informativeText = "Rain, snow and sunshine will show around Kiko. Weather comes from Open-Meteo."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "London, Kathmandu…"
        field.stringValue = pet.weather.city ?? ""
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        pet.weather.setCity(name) { [weak self] found in
            if found == nil {
                let a = NSAlert()
                a.messageText = "Kiko couldn't find “\(name)”."
                a.informativeText = "Check the spelling, or try a bigger city nearby."
                _ = a.runModal()
            } else {
                self?.pet.wave()
            }
        }
    }
}
