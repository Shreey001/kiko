# Changelog

All notable changes to Kiko. Versions follow `VERSION`; each one is published as a GitHub release with a `.dmg`.

## 1.0.2 — 18 December 2026

### New
- **She comes to see your cursor.** When you stop the pointer a little way from her, she walks over, stops just short and has a look.
- **She follows the Dock.** Show the Dock (with auto-hide off) and she hops up to walk above it; hide it and she drops back down. Her bamboo moves with her.

### Fixed
- Read aloud now starts when her caption appears, not while she's still running over to you.
- The notch no longer disappears when you switch from one full-screen app to another. It only goes away when you're back on the desktop.

### Changed
- **Bigger Kiko in the notch.** On Macs without a camera notch (like the MacBook Air M1) she's 25% bigger, with the island only 5 points taller. On Macs with a notch she's 30% bigger and lives in the visible strips either side of the camera, instead of mostly hidden behind it, now and then walking behind the notch to the other side.

## 1.0.1 — 18 December 2026

### New
- **A proper first hello.** After the welcome guide, Kiko Home opens and Kiko steps out of her picture: the picture turns into her empty bamboo spot, she stands right there, says hi, and hops down to the bottom of your screen. Her picture comes back when she lands.

### Changed
- Everyone sees the redesigned welcome guide once, and new installs always start with it.
- The morning brief waits until you've finished the welcome guide.

### Fixed
- Read aloud and the morning brief no longer read emoji out loud (the voice said "tanabata tree" for 🎋).

## 1.0.0 — 17 December 2026

Kiko's first proper release.

### Her life
- Walks, trots and runs along the bottom of the screen and the tops of windows, and rides along when you move a window.
- Sits on window edges swinging her legs, peeks in from the screen edge, climbs her bamboo stalk and slides down.
- Naps when you're away, with new fall-asleep and wake-up animations and tiny snores.
- 12 dance moves, including moonwalk and conga that travel across the screen.
- Gets bored and works on her little laptop; sniffs the ground; plays leaf catch, laser, butterfly and tug of war.

### The notch
- Moves into the notch in full-screen apps, or always if you like.
- Now Playing: artwork and song time beside the notch, with Kiko dancing; only real songs make her dance, in turns with normal life.
- Focus timers with pause, stop and +5 minutes, reminders, your next calendar event, and little heads-ups (AirPods, charging, low battery).

### Keeps you posted
- One-click Connect for Claude Code, Gemini CLI and Codex; alerts say what the session did.
- Other apps' notifications through Accessibility, with per-app switches. Text stays on your Mac.
- On-device summaries, a recap when updates pile up or you come back, and a morning brief when you start your Mac.
- Read aloud with a Mac voice of your choice.
- Shortcuts anywhere: **⌥⌘R** what did I miss, **⌥⌘M** sounds on or off.

### Look and feel
- New app icon and a menu bar face that changes with her mood (sleeping, dancing, working).
- Her own sounds: chirps, purrs, munching, snores, yawns, a startled squeak.
- Settings with tabs for General, Behaviour, Movement, Notch, Effects, Agents, Notifications and Sound; a sound button at the top of her menu.
- A new 6-step welcome guide that sets everything up.

### Fixed
- Kiko no longer disappears after swiping between desktops.
- System sounds and notification dings no longer make her dance.
- Call and microphone detection removed (it hid her during music).
- The keyboard-watching typing feature removed; typing is now a bored "working" moment.

### Under the hood
- Licensed GPL-3.0, with credits to boring.notch, DynamicNotch and MediaRemoteAdapter.
- `make-dmg.sh` builds the installer; pushing a `v*` tag builds and publishes a release on GitHub.
