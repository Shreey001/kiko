<p align="center"><img src="docs/hero.png" alt="Kiko, a red panda desktop pet for macOS" width="800"></p>

# Kiko 🎋

A little red panda who lives on your Mac. She wanders along the bottom of your screen and the tops of your windows, naps when you're away and dances to your songs. She moves into the notch when you go full screen, and comes running with news from your coding agents and your apps.

**Website:** [kiko-khaki.vercel.app](https://kiko-khaki.vercel.app)

Made in Nepal, for the red pandas of Nepal. Fewer than 10,000 are left in the wild; Kiko's menu links to [Red Panda Network](https://redpandanetwork.org), who protect them.

## Install

1. Download Kiko from [the website](https://kiko-khaki.vercel.app) or [Releases](../../releases).
2. Open it and drag **Kiko** into **Applications**.
3. Open Kiko from Applications. The first time, macOS says it can't check the app, because Kiko isn't signed with a paid Apple developer account. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

Prefer Terminal? `xattr -dr com.apple.quarantine /Applications/Kiko.app` does the same.

Kiko needs macOS 13 or later. Look for her face in your menu bar: everything lives there.

## What she does

**Her little life**
- Walks, trots and runs along the bottom of the screen and the tops of your windows, and rides along when you move a window
- Sits on window edges swinging her legs, peeks in from the screen edge, climbs her bamboo stalk and slides down
- Naps when you've been away a while (with tiny snores), and wakes up happy when you're back
- Dances to music with 12 different moves, in turns with normal life so she isn't dancing all the time
- Eats bamboo and apples, plays games (leaf catch, laser, butterfly, tug of war), gets bored and works on her little laptop
- Click to pet her, drag to carry her

**The notch**
- In full-screen apps (or always, if you like) she moves into the notch
- Now Playing: the song's artwork and time on one side, Kiko dancing on the other
- Focus timers, reminders, your next calendar event, and little heads-ups like AirPods connecting or low battery

**She keeps you posted**
- **Coding agents:** one-click Connect for Claude Code, Gemini CLI and Codex (Settings → Agents). When a session finishes or needs your OK, she tells you what it did.
- **Other apps:** WhatsApp, Mail, Slack and anything else that shows a banner (needs Accessibility permission; the text stays on your Mac).
- **Summaries:** one short line per update, and a sum-up when several pile up or when you come back. Uses Apple's on-device model when your Mac has it.
- **Morning brief:** when you start your Mac, a hello with the weather, your next event and anything waiting.
- **Read aloud** with your Mac's voice, or just a squeak.
- **⌥⌘R** anywhere: "what did I miss?" **⌥⌘M**: her sounds on or off.

## Build it yourself

```
git clone https://github.com/Shreey001/kiko.git
cd kiko
bash make-app.sh      # builds Kiko.app
open Kiko.app
bash make-dmg.sh      # builds dist/Kiko-<version>.dmg
```

You need the Xcode command line tools (`xcode-select --install`). Releases are built by GitHub Actions: push a tag like `v1.0.0` and `.github/workflows/release.yml` builds the disk image and publishes it.

## Agent alerts by hand

Connect in Settings does this for you. Anything else can tell Kiko something by writing a line to `~/.kiko/inbox`:

```
echo "done|tests passed 🎋" >> ~/.kiko/inbox
echo "needs|deploy needs your OK" >> ~/.kiko/inbox
```

## Privacy

Kiko never records audio or video and sends nothing anywhere. Music is read from macOS's Now Playing information. Agent hooks only save the agent's own report into `~/.kiko/events` on your Mac. Notification text is read through Accessibility and kept in memory only. Summaries run on your Mac. The only network requests are the weather, for the city you choose.

## Files

- `Sources/Kiko/App/`: startup, the menu bar menu and every setting
- `Sources/Kiko/Pet/`: her brain, drawing, animation loop, sprites, food and bamboo
- `Sources/Kiko/Features/`: notch, Now Playing, calendar, agents, notifications, summaries, sounds, shortcuts, weather
- `Sources/Kiko/UI/`: Settings, Kiko Home, the welcome guide, theme
- `Sources/Kiko/Sprites/`: all art and sounds
- `HANDOFF.md`: a detailed log of how everything works and why

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## Licence and credits

Kiko is free software under the **GNU GPL v3** (see `LICENSE`). The notch draws on [boring.notch](https://github.com/TheBoredTeam/boring.notch) and [DynamicNotch](https://github.com/jackson-storm/DynamicNotch), and Now Playing uses [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter); see `THIRD_PARTY_NOTICES`. Kiko's sounds were made with ElevenLabs and her art with Nano Banana.
