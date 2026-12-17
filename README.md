# Kiko 🎋

A little red panda who lives on your Mac, in a bamboo stalk at the edge of your screen.

Made in Nepal, for the red pandas of Nepal. Red pandas are endangered: there may be fewer than 10,000 left in the wild. Kiko's menu has a link to Red Panda Network, who protect them.

## Run it

```
cd ~/Desktop/kiko/KikoApp
swift run -c release
```

Kiko walks out, a bamboo stalk grows at the bottom right, and a 🍃 leaf appears in your menu bar. Press Ctrl+C in Terminal to stop.

## Make a real app

```
bash make-app.sh
open Kiko.app
```

Drag `Kiko.app` into Applications. Start at login: System Settings → General → Login Items → add Kiko.

## What Kiko does

- **Walks** along the bottom of your screen and along the tops of your windows
- **Hops** up onto windows, and falls off if you move the window ("whoa!")
- **Climbs the bamboo**, naps draped over the top, then slides down ("wheee!")
- **Peeks** from the left edge of the screen, and runs off if your cursor comes close
- **Curls up asleep** when you've been away 3 minutes, and is sleepier late at night
- **Dances** when music plays anywhere on your Mac, with little floating notes (toggle in the menu)
- **Chases a laser pointer toy**: lead the dot with your mouse, or let it wander
- **Butterfly flutter 🦋**: your moving cursor becomes a flower she orbits; when the mouse rests she wanders on her own, and Kiko stalks along her ledge, crouches and pounces with a hop as the butterfly darts away (Play a game → Butterfly flutter). She also sometimes releases one all on her own while roaming
- **Sits quietly or hides** while the microphone or camera is in use — choose her call behaviour in the menu
- **Waits in a notch** at the top of the screen while a fullscreen app is showing: a miniature Kiko sits fully inside the black island, pads and sprints from side to side, peeks over the edge, waves, nibbles snacks, hides in games of hide-and-seek, naps, dances to music and leans toward your cursor, with her speech bubbles and music notes tucked inside the notch too. Click the island and it unfolds into a bigger card with Kiko, her live stats (energy, joy, hunger, bamboo stash, today's steps and snacks) and Apple/Bamboo buttons to feed her right there; click again to fold it away. Alerts and reminders unfold from the island so nothing is missed; during calls she hushes, tucks away or ignores them with the same setting as the full pet (toggle in Settings)
- **Kiko's day**: a stats card with steps, window visits, naps, snacks, pets, games, dances, calls, laser catches and time spent together, plus all-time totals
- **Click** for a reaction, **double-click** to make her hop, **drag** to pick her up (she falls when you let go)
- **Menu 🍃**: feed bamboo (the stalk grows taller!), give an apple, climb, nap, wave, dance, come here, Kiko's day, games, laser toy, red panda facts, help real red pandas, size, wander on/off, music, call and notch settings

## Privacy

Kiko never records audio or video. Music, microphone and camera use is detected with macOS's public "in use" flags, which need no permissions and can't see or hear any content. On macOS 13, she checks whether the default audio device is running; macOS 14.2 and later also tell her which app is using it.

## Agent alerts (Claude Code, Codex, anything)

Kiko reads `~/.kiko/inbox`. Any line written there makes her run to your cursor with the message. If a fullscreen app is showing, the message unfolds from her notch at the top of the screen instead:

```
echo "done|tests passed 🎋" >> ~/.kiko/inbox
echo "needs|Claude needs your OK" >> ~/.kiko/inbox
```

**Claude Code:** menu 🍃 → Agent alerts → Copy Claude Code hooks, then paste into `~/.claude/settings.json`.
**Codex:** add to `~/.codex/config.toml`: `notify = ["sh", "-c", "echo 'done|Codex is done 🎋' >> ~/.kiko/inbox"]`

## Files

- `Sources/Kiko/App/`: startup, the menu bar menu (`AppDelegate.swift`) and every saved setting (`Preferences.swift`)
- `Sources/Kiko/Pet/`: her brain (`Pet.swift`), drawing and click-through (`PetView.swift`), the display-synced animation loop, sprites loader, food, bamboo, little moments, facts
- `Sources/Kiko/Games/`: laser pointer, butterfly, falling leaves, tug of war
- `Sources/Kiko/Features/`: the fullscreen notch, agent alerts, weather, reminders, battery, music/mic/camera detection
- `Sources/Kiko/UI/`: Kiko Home (with the Today tab), Settings, the welcome guide, the menu status card, and `Theme.swift` (all colours, light and dark)
- `Sources/Kiko/Sprites/`: every sprite, grouped by action (Idle, Moving, Hanging, Play, Moods, Food, Props, Festive), plus `sprites.json` (their real sizes). Code asks for sprites by name only, so moving one between folders is safe.

## Licence

Kiko is free software under the **GNU General Public License v3.0** (see `LICENSE`).
Its notch features adapt code from [boring.notch](https://github.com/TheBoredTeam/boring.notch) and
[DynamicNotch](https://github.com/jackson-storm/DynamicNotch) (both GPL-3.0), and bundle
MediaRemoteAdapter (BSD 3-Clause). Credits and notices are in `THIRD_PARTY_NOTICES`.
