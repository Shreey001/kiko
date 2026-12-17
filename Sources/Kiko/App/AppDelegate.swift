import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var pet: Pet!
    private var status: NSStatusItem!
    private var welcomeWindow: WelcomeWindow?
    private var homeWindow: HomeWindow?
    private var settingsWindow: SettingsWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AgentInbox.prepare()
        pet = Pet(unit: KikoPrefs.savedSize)
        KikoPrefs.load(into: pet)
        pet.start()
        installKeyboardShortcuts()
        // Anywhere on the Mac: ⌥⌘R hear what you missed, ⌥⌘M mute her sounds.
        // ⌥⌘R recap, ⌥⌘M mute. Fall back to ⌃⌥⌘ if another app owns them.
        let optionCommand = 2048 | 256, withControl = 2048 | 256 | 4096
        let recap: () -> Void = { [weak self] in self?.pet.recapNow() }
        var ok = HotKeys.shared.register(keyCode: 15, modifiers: optionCommand, recap)
        if !ok, HotKeys.shared.register(keyCode: 15, modifiers: withControl, recap) { HotKeys.recapLabel = "⌃⌥⌘R"; ok = true }
        HotKeys.registered[HotKeys.recapLabel] = ok
        let mute: () -> Void = { [weak self] in
            KikoUpdates.sounds.toggle()
            if !KikoUpdates.sounds { SoundBoard.shared.stopAll() } else { SoundBoard.shared.play(.chirp) }
            self?.pet.say(KikoUpdates.sounds ? "sounds on 🔊" : "shh… sounds off 🔇")
            NotificationCenter.default.post(name: .kikoSoundsChanged, object: nil)
        }
        ok = HotKeys.shared.register(keyCode: 46, modifiers: optionCommand, mute)
        if !ok, HotKeys.shared.register(keyCode: 46, modifiers: withControl, mute) { HotKeys.muteLabel = "⌃⌥⌘M"; ok = true }
        HotKeys.registered[HotKeys.muteLabel] = ok
        pet.notch.onOpenSettings = { [weak self] page in
            self?.openSettings(page == "effects" ? .effects : .notch)
        }

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = Sprites.menuBarIcon("kiko") ?? NSImage(systemSymbolName: "leaf", accessibilityDescription: "Kiko")
        status.button?.image?.accessibilityDescription = "Kiko"
        // The menu bar face follows her mood: asleep, dancing, working.
        let moodTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.updateMenuBarIcon() }
        RunLoop.main.add(moodTimer, forMode: .common)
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

    /// Kiko is a menu bar app, so it has no menu bar of its own and the usual shortcuts
    /// (⌘W, ⌘C, ⌘V…) wouldn't reach its windows. A hidden main menu brings them back.
    private func installKeyboardShortcuts() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let app = NSMenu(title: "Kiko")
        app.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Quit Kiko", action: #selector(quit), keyEquivalent: "q").target = self
        appItem.submenu = app
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }

    func applicationWillTerminate(_ notification: Notification) { pet.stop() }

    func menuNeedsUpdate(_ menu: NSMenu) { fill(menu) }

    // MARK: building the menu

    /// Fills a menu with everything Kiko can do. Used for the menu bar and for right-clicking Kiko.
    /// Status card and Home/Her day on top, then care and play, then where she is, then settings.
    private func fill(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false

        let card = NSMenuItem()
        card.view = StatusCardView(pet: pet, mood: moodWord)
        menu.addItem(card)
        let row = NSMenuItem()
        row.view = MenuButtonRow([
            (title: "Kiko Home", icon: KikoTheme.menuIcon("home", fallback: "house"), action: { [weak self] in self?.showHome() }),
            (title: "Her day", icon: KikoTheme.menuIcon("day", fallback: "chart.bar"), action: { [weak self] in self?.showStats() })
        ])
        menu.addItem(row)
        menu.addItem(.separator())

        if pet.isHidden {
            menu.addItem(item("Show Kiko", "pawprint.fill", #selector(showKiko), "k"))
            menu.addItem(focusAndReminders())
            menu.addItem(.separator())
            addBottomItems(menu)
            return
        }

        let feed = item("Feed bamboo", "leaf.fill", #selector(feed), "f")
        if pet.tooTired { feed.attributedTitle = twoLine("Feed bamboo", "She's out of energy") }
        menu.addItem(feed)
        let dancing = pet.isDancing
        menu.addItem(item(dancing ? "Stop dancing" : "Dance", dancing ? "stop.circle" : "music.note",
                          #selector(toggleDance), ""))
        menu.addItem(doSomething())
        menu.addItem(play())
        menu.addItem(focusAndReminders())
        menu.addItem(.separator())

        let home = item("Come home", "house", #selector(comeHome), "")
        home.toolTip = "She runs straight to her home spot in the middle of the screen."
        menu.addItem(home)
        let wander = item("Wander on her own", "figure.walk", #selector(toggleWander), "")
        wander.state = pet.wander ? .on : .off
        wander.toolTip = "Turn off and she stays close to where she is."
        menu.addItem(wander)
        menu.addItem(hideMenu())
        menu.addItem(.separator())
        addBottomItems(menu)
    }

    /// Hide for a while, or until you bring her back.
    private func hideMenu() -> NSMenuItem {
        var items: [NSMenuItem] = []
        for (title, minutes) in [("For 15 minutes", 15.0), ("For 30 minutes", 30.0), ("For 1 hour", 60.0), ("For 2 hours", 120.0)] {
            let it = item(title, nil, #selector(hideFor(_:)), "")
            it.representedObject = minutes
            items.append(it)
        }
        items.append(.separator())
        items.append(item("Until I bring her back", nil, #selector(hideKiko), "k"))
        return submenu("Hide Kiko", "eye.slash", items)
    }

    /// Settings, the test lab, red pandas and quit: the bottom of every menu.
    private func addBottomItems(_ menu: NSMenu) {
        menu.addItem(item("Settings…", "gearshape", #selector(showSettings), ","))
        menu.addItem(testLab())
        menu.addItem(item("Help real red pandas", "heart", #selector(help), ""))
        menu.addItem(.separator())
        menu.addItem(item("Quit Kiko", "power", #selector(quit), "q"))
    }

    private func doSomething() -> NSMenuItem {
        submenu("Do something", "pawprint", [
            item("Give an apple", "applelogo", #selector(apple), ""),
            item("Climb the bamboo", "arrow.up.to.line", #selector(climb), ""),
            item("Take a nap", "moon.zzz", #selector(nap), "n"),
            item("Wave hello", "hand.wave", #selector(wave), ""),
            item("Come here", "figure.walk", #selector(comeHere), "c"),
            .separator(),
            item("Tell me a red panda fact", "lightbulb", #selector(fact), "")
        ])
    }

    private func play() -> NSMenuItem {
        let laser = item("Laser pointer", "circle.circle", #selector(toggleLaser), "")
        laser.state = pet.laserRunning ? .on : .off
        let butterfly = item("Butterfly", "ladybug", #selector(toggleButterfly), "")
        butterfly.state = pet.butterflyRunning ? .on : .off
        return submenu("Play", "gamecontroller", [
            item("Catch the falling leaves", "leaf", #selector(leafGame), ""),
            item("Hide and seek", "eye", #selector(hideSeek), ""),
            item("Tug of war", "hand.raised", #selector(tugGame), ""),
            .separator(),
            laser,
            butterfly
        ])
    }

    private func focusAndReminders() -> NSMenuItem {
        let n = pet.notch
        let s = Int(ceil(n.focusRemaining))
        let clock = String(format: "%d:%02d", s / 60, s % 60)
        var items: [NSMenuItem]
        if n.timerActive {
            let pause = item(n.isFocusRunning ? "Pause timer (\(clock) left)" : "Resume timer (\(clock) left)",
                             "timer", #selector(toggleFocus), "")
            pause.state = n.isFocusRunning ? .on : .off
            items = [pause, item("Add 5 minutes", nil, #selector(addFiveMinutes), ""),
                     item("Stop timer", nil, #selector(stopTimer), "")]
        } else {
            items = []
            for m in [25, 15, 5] {
                let it = item(m == 25 ? "Focus for 25 minutes" : "Timer for \(m) minutes", m == 25 ? "timer" : nil,
                              #selector(startTimer(_:)), "")
                it.representedObject = Double(m)
                items.append(it)
            }
        }
        items += [.separator(), item("Remind me…", "alarm", #selector(remindMe), "r")]
        let upcoming = Reminders.all
        if !upcoming.isEmpty {
            let f = DateFormatter()
            f.timeStyle = .short
            f.dateStyle = Calendar.current.isDateInToday(upcoming.last!.due) ? .none : .short
            items.append(.separator())
            items.append(sectionHeader("Upcoming · click to cancel"))
            for r in upcoming {
                let it = item("\(f.string(from: r.due))  \(r.text)", "xmark.circle", #selector(cancelReminder(_:)), "")
                it.representedObject = r.id.uuidString
                items.append(it)
            }
        }
        let parent = submenu(n.timerActive ? "Timer · \(clock)\(n.isFocusRunning ? "" : " (paused)")" : "Timers and reminders",
                             "timer", items)
        return parent
    }

    // MARK: menu helpers

    private func submenu(_ title: String, _ icon: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.image = symbol(icon)
        let m = NSMenu()
        m.autoenablesItems = false
        items.forEach { m.addItem($0) }
        parent.submenu = m
        return parent
    }

    private func sectionHeader(_ title: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.secondaryLabelColor])
        it.isEnabled = false
        return it
    }

    /// A title with a quieter second line under it.
    private func twoLine(_ title: String, _ note: String) -> NSAttributedString {
        let s = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
        s.append(NSAttributedString(string: "\n" + note, attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: KikoTheme.terracotta]))
        return s
    }

    /// Which painted icon (Sprites/Art/icon_*.png) stands in for each SF Symbol in the menu.
    private static let paintedIcons: [String: String] = [
        "pawprint.fill": "steps", "pawprint": "steps", "leaf.fill": "feed", "pin.fill": "stay",
        "eye.slash": "hide", "clock": "hour", "house": "home", "chart.bar": "day", "gearshape": "settings",
        "heart": "help", "power": "quit", "applelogo": "apple", "arrow.up.to.line": "climb",
        "moon.zzz": "nap", "hand.wave": "wave", "music.note": "dance", "figure.walk": "comehere",
        "lightbulb": "fact", "gamecontroller": "play", "circle.circle": "laser", "ladybug": "butterfly",
        "leaf": "leaves", "eye": "hideseek", "hand.raised": "tug", "timer": "focus", "alarm": "remind"
    ]

    private func symbol(_ name: String) -> NSImage? {
        if let art = Self.paintedIcons[name] { return KikoTheme.menuIcon(art, fallback: name) }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private func item(_ title: String, _ icon: String?, _ action: Selector, _ key: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        it.isEnabled = true
        if let icon = icon { it.image = symbol(icon) }
        return it
    }

    /// One or two words for how Kiko is right now, shown in the status card.
    private var moodWord: String {
        let s = pet.stats
        if pet.tooTired { return "Out of energy" }
        if pet.mode == .dance { return "Dancing" }
        if pet.laserRunning { return "Chasing the laser" }
        if pet.butterflyRunning { return "Chasing a butterfly" }
        if pet.mode == .sleep || pet.mode == .branch { return "Sleeping" }
        if pet.look == .charged { return "Charged up" }
        if pet.look == .low { return "Low battery" }
        if s.hunger > 80 { return "Hungry" }
        if s.energy < 25 { return "Sleepy" }
        if s.joy > 75 { return "Happy" }
        return "Curious"
    }

    /// Every behaviour on demand, plus pretend battery, weather and festivals.
    private func testLab() -> NSMenuItem {
        let lab = NSMenuItem(title: "Test lab", action: nil, keyEquivalent: "")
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
                                   ("Purr", "play.purr"), ("Peek from the screen edge", "play.edge"), ("Sniff the ground", "play.sniff"), ("Trot across the screen", "play.trot"),
                                   ("Throw her like a ball", "play.ball")])
        section("REACTIONS", [("Sneeze 🤧", "reaction.sneeze"), ("Shock 😮", "reaction.shock"),
                              ("Laugh 😆", "reaction.laugh"), ("Grumpy 😤", "reaction.grumpy"),
                              ("Sleepy 😴", "reaction.sleepy"), ("Working on her laptop 💻", "typing.demo")])
        section("GAMES", [("Hide and seek", "game.hide"), ("Catch the leaves", "game.leaves"), ("Tug of war", "game.tug")])
        section("MUSIC", [("Dance to music", "media.dance"), ("Stop dancing", "media.dance.stop")])
        section("UPDATES", [("Recap what I missed (\(HotKeys.recapLabel))", "news.recap"), ("Pretend agent update", "news.agent"),
                            ("Pretend app notification", "news.app"), ("Check my shortcuts", "news.keys")])
        section("LASER POINTER", [("Start the laser toy", "laser.start"), ("Stop the laser toy", "laser.stop")])
        section("BUTTERFLY", [("Release a butterfly", "butterfly.start"), ("Shoo the butterfly away", "butterfly.stop")])
        section("FULLSCREEN NOTCH", [("Now Playing status", "notch.nowplaying"), ("Peek from the notch", "notch.show"), ("Fold the notch away", "notch.hide"),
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

    // MARK: actions

    @objc private func feed() { pet.feed() }
    @objc private func apple() { pet.apple() }
    @objc private func climb() { pet.climbBamboo(fast: true) }
    @objc private func nap() { pet.nap() }
    @objc private func wave() { pet.wave() }
    @objc private func toggleDance() { pet.isDancing ? pet.stopDance() : pet.dance() }
    @objc private func comeHere() { pet.comeHere() }
    @objc private func fact() { pet.fact() }
    @objc private func help() { NSWorkspace.shared.open(Facts.helpURL) }
    @objc private func leafGame() { pet.startLeafGame() }
    @objc private func hideSeek() { pet.startHideAndSeek() }
    @objc private func tugGame() { pet.startTug() }
    @objc private func toggleLaser() { pet.toggleLaser() }
    @objc private func toggleButterfly() { pet.toggleButterfly() }
    @objc private func hideKiko() { pet.hide() }
    @objc private func hideFor(_ sender: NSMenuItem) { pet.hide(for: sender.representedObject as? Double ?? 60) }
    @objc private func comeHome() { pet.comeHome() }
    @objc private func toggleWander() { KikoPrefs.setWander(pet, !pet.wander) }
    @objc private func showKiko() { pet.show() }
    @objc private func toggleFocus() { pet.notch.toggleFocus() }
    private var menuBarMood = "kiko"
    private func updateMenuBarIcon() {
        let mood = pet.menuBarMood
        guard mood != menuBarMood, let img = Sprites.menuBarIcon(mood) else { return }
        menuBarMood = mood
        img.accessibilityDescription = "Kiko"
        status.button?.image = img
    }

    @objc private func stopTimer() { pet.notch.stopTimer() }
    @objc private func addFiveMinutes() { pet.notch.addToTimer(minutes: 5) }
    @objc private func startTimer(_ sender: NSMenuItem) { pet.notch.startTimer(minutes: sender.representedObject as? Double ?? 5) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func showWelcome() {
        if welcomeWindow == nil {
            welcomeWindow = WelcomeWindow(pet: pet) { [weak self] in
                // Guide done: her home opens, she pops up on top of it, says hi, and hops down.
                guard let self = self else { return }
                self.showHome()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    if let home = self.homeWindow { self.pet.entrance(from: home) }
                }
            }
        }
        welcomeWindow?.present()
    }

    @objc private func showHome() { openHome(.overview) }

    /// "Her day" opens Kiko Home on the Today tab.
    @objc private func showStats() {
        pet.refreshStatsDay()
        openHome(.today)
    }

    private func openHome(_ tab: HomeTab) {
        if homeWindow == nil {
            homeWindow = HomeWindow(pet: pet) { [weak self] in self?.showSettings() }
        }
        homeWindow?.present(tab: tab)
    }

    @objc private func showSettings() { openSettings(nil) }

    private func openSettings(_ tab: SettingsTab?) {
        if settingsWindow == nil {
            settingsWindow = SettingsWindow(pet: pet) { [weak self] in self?.showWelcome() }
        }
        settingsWindow?.present(tab: tab)
    }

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
}
