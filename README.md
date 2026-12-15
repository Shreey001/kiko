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

- `Sources/Kiko/Pet.swift`: her brain (walking, hopping, climbing, sleeping)
- `Sources/Kiko/FrameDriver.swift`: display-synced animation loop (60/120 Hz)
- `Sources/Kiko/Bamboo.swift`: the bamboo stalk
- `Sources/Kiko/PetView.swift`: drawing, speech bubble, click-through
- `Sources/Kiko/AppDelegate.swift`: menu bar
- `Sources/Kiko/MediaUse.swift`: permission-free music/mic/camera detection
- `Sources/Kiko/LaserGame.swift`: the laser pointer toy and its overlay
- `Sources/Kiko/ButterflyGame.swift`: the cursor butterfly toy and its overlay
- `Sources/Kiko/StatsWindow.swift`: the “Kiko's day” stats card
- `Sources/Kiko/NotchBar.swift`: the fullscreen notch and its alert card
- `Sources/Kiko/Facts.swift`: red panda facts
- `Sources/Kiko/AgentInbox.swift`: agent alerts
- `Sources/Kiko/Sprites/`: 38 sprites cut from your sheets, plus `sprites.json` (their real sizes)
